import FoundationModels
import Foundation
@Generable struct Line { @Guide(description: "une phrase de 25 mots maximum, en français, tutoiement") var sentence: String }
let inst = """
Tu résumes en une phrase la nuit d'un athlète à partir de ses chiffres. Utilise uniquement les chiffres fournis, recopiés tels quels. \
N'ajoute aucun conseil médical, aucun chiffre, aucune cause. Réponds en français.
"""
let cases = [
 "sommeil 6 h 12 (habituel 7 h 30) · VFC 48 ms (habituelle 61 ms) · FC repos 54 (habituelle 49)",
 "sommeil 8 h 05 (habituel 7 h 20) · VFC 72 ms (habituelle 65 ms) · FC repos 45 (habituelle 47)",
 "sommeil 7 h 01 (habituel 7 h 00) · VFC 60 ms (habituelle 61 ms) · FC repos 50 (habituelle 50)",
 "sommeil 4 h 40 (habituel 7 h 10) · VFC absente · FC repos 58 (habituelle 51) · température +0,6 °C",
 "sommeil 7 h 45 · VFC 39 ms (habituelle 41 ms) · FC repos 62 (habituelle 60) · alcool noté hier",
]
let num = try! NSRegularExpression(pattern: "[0-9]+([,.][0-9]+)?")
func nums(_ s: String) -> Set<String> { Set(num.matches(in: s, range: NSRange(s.startIndex..., in: s)).map { String(s[Range($0.range, in: s)!]) }) }
for run in 1...2 { for c in cases {
  let s = LanguageModelSession(instructions: inst)
  do { let r = try await s.respond(to: c, generating: Line.self).content.sentence
    let invented = nums(r).subtracting(nums(c))
    print(invented.isEmpty ? "FIDÈLE" : "INVENTÉ \(invented)", "| \(r)")
  } catch { print("ERR", error) } } }
