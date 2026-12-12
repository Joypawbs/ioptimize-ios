import AVFoundation
import Photos
import SwiftUI
import UIKit

// Revisión de fotos: duplicadas, capturas de pantalla viejas y videos pesados. iOptimize solo
// propone; borrar siempre pasa por la confirmación del sistema de iOS, y lo borrado va a
// «Eliminados recientemente» durante 30 días. Las fotos no salen del iPhone: se analizan aquí.

/// Agrupa fotos casi iguales: misma resolución y huella (dHash de 64 bits) a 3 bits o menos.
enum DuplicateFinder {
    struct Item: Equatable {
        let id: String
        let hash: UInt64
        let width: Int
        let height: Int
    }

    static func groups(_ items: [Item], maxDistance: Int = 3) -> [[String]] {
        var result: [[String]] = []
        let buckets = Dictionary(grouping: items) { "\($0.width)x\($0.height)" }
        for bucket in buckets.values where bucket.count > 1 {
            var used = Set<Int>()
            for i in bucket.indices where !used.contains(i) {
                var group = [bucket[i].id]
                for j in bucket.indices where j > i && !used.contains(j) {
                    if (bucket[i].hash ^ bucket[j].hash).nonzeroBitCount <= maxDistance {
                        group.append(bucket[j].id)
                        used.insert(j)
                    }
                }
                if group.count > 1 { result.append(group) }
            }
        }
        return result
    }

    /// dHash: la imagen reducida a 9x8 en grises; cada bit dice si un píxel es más claro que el de al lado.
    static func dHash(_ image: CGImage) -> UInt64? {
        var pixels = [UInt8](repeating: 0, count: 72)
        guard let context = CGContext(data: &pixels, width: 9, height: 8, bitsPerComponent: 8, bytesPerRow: 9,
                                      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return nil }
        context.interpolationQuality = .medium
        context.draw(image, in: CGRect(x: 0, y: 0, width: 9, height: 8))
        var hash: UInt64 = 0
        for row in 0..<8 {
            for col in 0..<8 {
                hash <<= 1
                if pixels[row * 9 + col] > pixels[row * 9 + col + 1] { hash |= 1 }
            }
        }
        return hash
    }
}

@MainActor
@Observable
final class PhotoReview {
    enum State: Equatable { case idle, denied, scanning(Double), ready }

    struct HeavyVideo: Identifiable {
        let id: String
        let bytes: Int64
        let duration: TimeInterval
    }

    private(set) var state: State = .idle
    private(set) var duplicateGroups: [[String]] = []
    private(set) var oldScreenshots: [String] = []
    private(set) var heavyVideos: [HeavyVideo] = []
    var selected = Set<String>()

    static let photoLimit = 2_000
    static let screenshotAge: TimeInterval = 30 * 86_400

    func scan() async {
        let status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        guard status == .authorized || status == .limited else { state = .denied; return }
        state = .scanning(0)
        selected = []

        // Capturas de pantalla de hace más de 30 días
        let shots = PHFetchOptions()
        shots.predicate = NSPredicate(format: "(mediaSubtypes & %d) != 0 AND creationDate < %@",
                                      PHAssetMediaSubtype.photoScreenshot.rawValue, Date().addingTimeInterval(-Self.screenshotAge) as NSDate)
        shots.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: true)]
        var screenshotIDs: [String] = []
        PHAsset.fetchAssets(with: .image, options: shots).enumerateObjects { asset, _, _ in screenshotIDs.append(asset.localIdentifier) }
        oldScreenshots = screenshotIDs

        // Duplicadas entre las fotos más recientes
        let recent = PHFetchOptions()
        recent.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        recent.fetchLimit = Self.photoLimit
        var assets: [PHAsset] = []
        PHAsset.fetchAssets(with: .image, options: recent).enumerateObjects { asset, _, _ in assets.append(asset) }
        let total = max(assets.count, 1)
        var items: [DuplicateFinder.Item] = []
        for (index, asset) in assets.enumerated() {
            if let hash = await Self.hash(for: asset) {
                items.append(.init(id: asset.localIdentifier, hash: hash, width: asset.pixelWidth, height: asset.pixelHeight))
            }
            if index % 50 == 0 { state = .scanning(Double(index) / Double(total) * 0.8) }
        }
        duplicateGroups = DuplicateFinder.groups(items)
        // En cada grupo se propone borrar todas menos la primera (la más reciente)
        for group in duplicateGroups { selected.formUnion(group.dropFirst()) }

        // Videos: el tamaño real del archivo, solo de los que están en el iPhone (sin descargar de iCloud)
        var videos: [HeavyVideo] = []
        let videoAssets = PHAsset.fetchAssets(with: .video, options: nil)
        var videoList: [PHAsset] = []
        videoAssets.enumerateObjects { asset, _, _ in videoList.append(asset) }
        for (index, asset) in videoList.enumerated() {
            if let bytes = await Self.fileSize(of: asset), bytes >= 100_000_000 {
                videos.append(HeavyVideo(id: asset.localIdentifier, bytes: bytes, duration: asset.duration))
            }
            if index % 10 == 0 { state = .scanning(0.8 + Double(index) / Double(max(videoList.count, 1)) * 0.2) }
        }
        heavyVideos = videos.sorted { $0.bytes > $1.bytes }
        state = .ready
    }

    /// Pide a iOS borrar lo seleccionado. iOS muestra su propia confirmación; si se cancela, no se borra nada.
    func deleteSelected() async {
        let ids = Array(selected)
        let assets = PHAsset.fetchAssets(withLocalIdentifiers: ids, options: nil)
        do {
            try await PHPhotoLibrary.shared().performChanges { PHAssetChangeRequest.deleteAssets(assets) }
            let gone = Set(ids)
            duplicateGroups = duplicateGroups.map { $0.filter { !gone.contains($0) } }.filter { $0.count > 1 }
            oldScreenshots.removeAll { gone.contains($0) }
            heavyVideos.removeAll { gone.contains($0.id) }
            selected = []
        } catch {
            // Cancelado en la confirmación de iOS: no se toca nada
        }
    }

    private nonisolated static func hash(for asset: PHAsset) async -> UInt64? {
        await withCheckedContinuation { continuation in
            let options = PHImageRequestOptions()
            options.deliveryMode = .fastFormat
            options.resizeMode = .fast
            options.isNetworkAccessAllowed = false
            options.isSynchronous = false
            PHImageManager.default().requestImage(for: asset, targetSize: CGSize(width: 64, height: 64),
                                                  contentMode: .aspectFill, options: options) { image, _ in
                continuation.resume(returning: image?.cgImage.flatMap(DuplicateFinder.dHash))
            }
        }
    }

    private nonisolated static func fileSize(of asset: PHAsset) async -> Int64? {
        await withCheckedContinuation { continuation in
            let options = PHVideoRequestOptions()
            options.isNetworkAccessAllowed = false
            options.deliveryMode = .highQualityFormat
            options.version = .current
            PHImageManager.default().requestAVAsset(forVideo: asset, options: options) { avAsset, _, _ in
                let url = (avAsset as? AVURLAsset)?.url
                let size = url.flatMap { try? $0.resourceValues(forKeys: [.fileSizeKey]).fileSize }
                continuation.resume(returning: size.map(Int64.init))
            }
        }
    }
}

struct PhotoReviewView: View {
    @State private var review = PhotoReview()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                intro
                switch review.state {
                case .idle:
                    EmptyView()
                case .denied:
                    ContentUnavailableView("Sin acceso a Fotos", systemImage: "photo.badge.exclamationmark",
                                           description: Text("Actívalo en Ajustes › iOptimize › Fotos para revisar tus fotos."))
                case .scanning(let progress):
                    ProgressView(value: progress) { Text("Revisando fotos…") }
                        .glassCard()
                case .ready:
                    results
                }
            }
            .padding(.horizontal)
            .padding(.bottom, 90)
        }
        .background { AppBackground() }
        .navigationTitle("Fotos")
        .safeAreaInset(edge: .bottom) {
            if !review.selected.isEmpty {
                Button(role: .destructive) {
                    Task { await review.deleteSelected() }
                } label: {
                    Label("Borrar \(review.selected.count) seleccionadas", systemImage: "trash")
                        .frame(maxWidth: .infinity).padding(.vertical, 6)
                }
                .buttonStyle(.glassProminent).tint(.red)
                .padding()
            }
        }
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Fotos que podrías borrar", systemImage: "photo.stack").font(.headline)
            Text("Busca fotos duplicadas (entre las \(PhotoReview.photoLimit) más recientes), capturas de pantalla de hace más de 30 días y videos de más de 100 MB guardados en el iPhone. Tú eliges qué borrar e iOS siempre te pide confirmarlo; lo borrado queda 30 días en «Eliminados recientemente».")
                .font(.subheadline).foregroundStyle(.secondary)
            Button {
                Task { await review.scan() }
            } label: {
                Label(review.state == .ready ? String(localized: "Revisar otra vez") : String(localized: "Revisar mis fotos"), systemImage: "magnifyingglass")
                    .frame(maxWidth: .infinity).padding(.vertical, 4)
            }
            .buttonStyle(.glassProminent)
            .disabled({ if case .scanning = review.state { true } else { false } }())
        }
        .glassCard()
    }

    @ViewBuilder
    private var results: some View {
        section("Duplicadas", count: review.duplicateGroups.count,
                empty: "No se encontraron fotos duplicadas.") {
            ForEach(review.duplicateGroups, id: \.self) { group in
                ThumbnailRow(ids: group, selected: $review.selected)
            }
        }
        section("Capturas de más de 30 días", count: review.oldScreenshots.count,
                empty: "No hay capturas de pantalla viejas.") {
            ThumbnailRow(ids: review.oldScreenshots, selected: $review.selected)
            Button(review.oldScreenshots.allSatisfy(review.selected.contains) ? String(localized: "Quitar selección") : String(localized: "Seleccionar todas")) {
                if review.oldScreenshots.allSatisfy(review.selected.contains) {
                    review.selected.subtract(review.oldScreenshots)
                } else {
                    review.selected.formUnion(review.oldScreenshots)
                }
            }
            .font(.footnote)
        }
        section("Videos pesados", count: review.heavyVideos.count,
                empty: "No hay videos de más de 100 MB en el iPhone.") {
            ForEach(review.heavyVideos) { video in
                HStack(spacing: 12) {
                    ThumbnailRow(ids: [video.id], selected: $review.selected)
                    VStack(alignment: .leading) {
                        Text(ByteCountFormatter.string(fromByteCount: video.bytes, countStyle: .file)).fontWeight(.semibold)
                        Text(Duration.seconds(video.duration).formatted(.time(pattern: .minuteSecond))).foregroundStyle(.secondary)
                    }
                    .font(.subheadline)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func section<Content: View>(_ title: LocalizedStringKey, count: Int, empty: LocalizedStringKey,
                                        @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(title).font(.headline)
                Spacer()
                Text("\(count)").foregroundStyle(.secondary).fontDesign(.rounded).monospacedDigit()
            }
            if count == 0 {
                Text(empty).font(.footnote).foregroundStyle(.secondary)
            } else {
                content()
            }
        }
        .glassCard()
    }
}

/// Miniaturas que se pueden marcar para borrar. Con VoiceOver cada una dice si está seleccionada.
private struct ThumbnailRow: View {
    let ids: [String]
    @Binding var selected: Set<String>

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(ids.prefix(60), id: \.self) { id in
                    Thumbnail(id: id, isSelected: selected.contains(id))
                        .onTapGesture { toggle(id) }
                        .accessibilityAddTraits(.isButton)
                        .accessibilityAddTraits(selected.contains(id) ? .isSelected : [])
                        .accessibilityLabel(Text("Foto"))
                        .accessibilityAction { toggle(id) }
                }
            }
        }
    }

    private func toggle(_ id: String) {
        if selected.contains(id) { selected.remove(id) } else { selected.insert(id) }
    }
}

private struct Thumbnail: View {
    let id: String
    let isSelected: Bool
    @State private var image: UIImage?

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Group {
                if let image {
                    Image(uiImage: image).resizable().scaledToFill()
                } else {
                    Rectangle().fill(.secondary.opacity(0.2))
                }
            }
            .frame(width: 76, height: 76)
            .clipShape(.rect(cornerRadius: 10))
            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                .font(.title3)
                .foregroundStyle(isSelected ? Color.red : Color.white)
                .shadow(radius: 2)
                .padding(4)
        }
        .task {
            guard image == nil, let asset = PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject else { return }
            let options = PHImageRequestOptions()
            options.deliveryMode = .opportunistic
            options.isNetworkAccessAllowed = false
            PHImageManager.default().requestImage(for: asset, targetSize: CGSize(width: 160, height: 160),
                                                  contentMode: .aspectFill, options: options) { result, _ in
                if let result { image = result }
            }
        }
    }
}
