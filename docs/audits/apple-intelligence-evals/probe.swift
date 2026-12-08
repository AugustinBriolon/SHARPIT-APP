import FoundationModels
import Foundation
let m = SystemLanguageModel.default
print("ondevice:", m.availability, "fr:", m.supportsLocale(Locale(identifier: "fr_FR")))
if m.isAvailable { print("context:", m.contextSize, "variant:", m.variant.displayName) }
let pcc = PrivateCloudComputeLanguageModel()
print("pcc:", pcc.availability)
