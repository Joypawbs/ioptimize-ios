// Arma iOptimize/Localizable.xcstrings desde tools/textos/en.json (clave en español → inglés).
// Uso: node tools/textos/armar.js   (el CI comprueba que no falte ninguna clave del compilador)
const fs = require("fs");
const path = require("path");
const raiz = path.join(__dirname, "..", "..");
const en = JSON.parse(fs.readFileSync(path.join(__dirname, "en.json"), "utf8"));
const strings = {};
for (const clave of Object.keys(en).sort()) {
  strings[clave] = { localizations: { en: { stringUnit: { state: "translated", value: en[clave] } } } };
}
const catalogo = { sourceLanguage: "es", strings, version: "1.0" };
fs.writeFileSync(path.join(raiz, "iOptimize", "Localizable.xcstrings"), JSON.stringify(catalogo, null, 2) + "\n");
console.log(`Localizable.xcstrings: ${Object.keys(strings).length} textos`);
