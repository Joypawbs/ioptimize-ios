// Arma los catálogos de textos desde tools/textos (clave en español → inglés):
//   en.json        → iOptimize/Localizable.xcstrings   (interfaz)
//   atajos-en.json → iOptimize/AppShortcuts.xcstrings  (frases de Siri)
// Uso: node tools/textos/armar.js   (el CI comprueba que no falte ninguna clave del compilador)
const fs = require("fs");
const path = require("path");
const raiz = path.join(__dirname, "..", "..");

function armar(origen, destino) {
  const en = JSON.parse(fs.readFileSync(path.join(__dirname, origen), "utf8"));
  const strings = {};
  for (const clave of Object.keys(en).sort()) {
    strings[clave] = { localizations: { en: { stringUnit: { state: "translated", value: en[clave] } } } };
  }
  const catalogo = { sourceLanguage: "es", strings, version: "1.0" };
  fs.writeFileSync(path.join(raiz, "iOptimize", destino), JSON.stringify(catalogo, null, 2) + "\n");
  console.log(`${destino}: ${Object.keys(strings).length} textos`);
}

armar("en.json", "Localizable.xcstrings");
armar("atajos-en.json", "AppShortcuts.xcstrings");
