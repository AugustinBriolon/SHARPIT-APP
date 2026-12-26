// The picture of a food the word table does not know. Run from the repository's root on a Mac with Apple Intelligence:
//   mkdir -p /tmp/dish && cp docs/audits/apple-intelligence-evals/dish.swift /tmp/dish/main.swift
//   echo 'enum SteelFoodWords { static let plate = "🍽️" }' > /tmp/dish/plate.swift
//   sed -n '/^\/\/\/ Apple.s on-device model/,$p' SHARPIT-APP/Steel/Food/SteelFoodSigns.swift | sed '1i import FoundationModels' > /tmp/dish/model.swift
//   swiftc /tmp/dish/*.swift -o /tmp/dish/run && /tmp/dish/run
// It compiles the app's own prompt and list, so the two cannot drift apart.
import Foundation

let foods: [(name: String, right: String)] = [
  ("Hachis parmentier", "🥔🥘🥩"), ("Blanquette à l'ancienne", "🍲🥘🥩"), ("Ratatouille", "🍆🥘🥦🍅"), ("Quiche lorraine", "🍕🍰"),
  ("Couscous royal", "🥘🍚🍲"), ("Bœuf bourguignon", "🥩🥘🍲"), ("Pad thaï", "🍜🍝"), ("Gyozas aux légumes", "🥟"),
  ("Tacos al pastor", "🌮"), ("Magret, cuit", "🍗🥩"), ("Quinoa, cuit", "🥣🍚"), ("Pastèque", "🍈🍎"), ("Aubergine grillée", "🍆"),
  ("Graines de chia", "🥜"), ("Moutarde de Dijon", "🧂"), ("Cristaline", "💧"), ("Bonbons Haribo", "🍬"), ("Raclette", "🧀"),
  ("Paella", "🥘🍚"), ("Croûtons", "🥖"),
]
var score = 0
for food in foods {
  let start = Date(), sign = await SteelFoodSignModel.pick(food.name) ?? "none"
  let isRight = food.right.contains(sign)
  if isRight { score += 1 }
  print(isRight ? "OK" : "KO", String(format: "%.1fs", Date().timeIntervalSince(start)), sign, food.name)
}
print("score \(score)/\(foods.count)")
