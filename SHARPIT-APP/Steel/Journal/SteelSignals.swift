import SwiftUI

/// The sign cut in the steel for each thing the journal follows.
enum SteelSignals {
    static func mark(_ id: String) -> (mark: SteelMark, ink: SteelInk) {
        if let known = known[id] { return known }
        return (.symbol("circle.hexagongrid.fill"), .copper)
    }

    /// The same sign before a word of the day's sentence.
    static func sign(_ id: String) -> SteelSign? {
        let known = mark(id)
        guard case .symbol(let name) = known.mark else { return nil }
        return SteelSign(symbol: name, ink: known.ink)
    }

    private static let known: [String: (mark: SteelMark, ink: SteelInk)] = [
        "metric_caffeine": (.symbol("cup.and.saucer.fill"), .gold), "metric_mood": (.symbol("face.smiling.inverse"), .moss), "metric_hydration": (.symbol("drop.fill"), .azure), "metric_driving": (.symbol("car.fill"), .copper),
        "steps_10k": (.symbol("figure.walk"), .copper), "stress_ok": (.symbol("waveform.path.ecg"), .moss), "nap": (.symbol("zzz"), .indigo), "cardio_20": (.symbol("heart.fill"), .rose),
        "strength_20": (.symbol("dumbbell.fill"), .plum), "sleep_target": (.symbol("bed.double.fill"), .indigo), "body_battery_ok": (.symbol("battery.75percent"), .moss), "hydration_sync": (.symbol("drop.fill"), .azure), "outdoor_minutes": (.symbol("tree.fill"), .moss),
        "fever": (.symbol("thermometer.high"), .copper), "menstruation": (.symbol("drop.fill"), .rose), "tobacco": (.symbol("smoke.fill"), .copper), "headache": (.symbol("brain.head.profile"), .rose), "pain": (.symbol("bandage.fill"), .rose),
        "allergies": (.symbol("allergens.fill"), .gold), "cold_congestion": (.symbol("facemask.fill"), .azure), "cramps": (.symbol("bolt.fill"), .copper), "abdominal_cramps": (.symbol("bolt.heart.fill"), .copper), "pregnant": (.symbol("figure.and.child.holdinghands"), .rose), "sexual_activity": (.symbol("heart.fill"), .rose),
        "medication": (.symbol("pills.fill"), .plum), "antibiotic": (.symbol("syringe.fill"), .plum), "contraception": (.symbol("pills.fill"), .rose), "cbd": (.symbol("leaf.fill"), .moss),
        "added_sugar": (.symbol("birthday.cake.fill"), .gold), "alcohol": (.symbol("wineglass.fill"), .plum), "meal_out": (.symbol("fork.knife"), .copper), "skipped_meal": (.symbol("fork.knife.circle.fill"), .copper),
        "diet_low_carb": (.symbol("carrot.fill"), .copper), "diet_keto": (.symbol("flame.fill"), .copper), "diet_gluten_free": (.symbol("laurel.leading"), .gold), "diet_dairy_free": (.symbol("drop.fill"), .azure), "diet_vegetarian": (.symbol("leaf.fill"), .moss), "diet_vegan": (.symbol("leaf.circle.fill"), .moss),
        "omega3": (.symbol("fish.fill"), .moss), "creatine": (.symbol("bolt.fill"), .moss), "vitamin_d": (.symbol("sun.max.fill"), .gold), "magnesium": (.letters("Mg"), .moss), "ashwagandha": (.symbol("camera.macro"), .moss), "multivitamin": (.symbol("pills.fill"), .gold),
        "zinc": (.letters("Zn"), .azure), "probiotic": (.symbol("microbe.fill"), .moss), "electrolytes": (.symbol("bolt.shield.fill"), .azure), "collagen": (.symbol("figure.stand"), .plum), "protein_powder": (.symbol("waterbottle.fill"), .plum), "hydration_quality": (.symbol("drop.circle.fill"), .azure),
        "late_meal": (.symbol("fork.knife"), .indigo), "device_in_bed": (.symbol("iphone"), .indigo), "shared_bed": (.symbol("person.2.fill"), .indigo), "earplugs": (.symbol("ear.fill"), .indigo), "sleep_mask": (.symbol("eye.slash.fill"), .indigo), "pet_in_room": (.symbol("pawprint.fill"), .indigo), "melatonin": (.symbol("moon.fill"), .indigo),
        "intermittent_fasting": (.symbol("hourglass"), .copper), "sun_exposure": (.symbol("sun.max.fill"), .gold), "massage": (.symbol("hand.raised.fill"), .rose), "mobility": (.symbol("figure.flexibility"), .moss), "meditation": (.symbol("figure.mind.and.body"), .plum), "easy_walk": (.symbol("figure.walk"), .moss), "pneumatic_recovery": (.symbol("wind"), .azure),
        "night_work": (.symbol("moon.stars.fill"), .indigo), "sauna": (.symbol("flame.fill"), .copper), "cold_shower": (.symbol("shower.fill"), .azure), "ice_bath": (.symbol("snowflake"), .azure), "cupping": (.symbol("circle.circle.fill"), .rose), "chiropractor": (.symbol("stethoscope"), .plum), "yoga": (.symbol("figure.yoga"), .plum),
    ]
}

/// A thing followed or not, its sign lit with its switch.
struct SteelSignalSwitch: View {
    let journal: JournalStore
    let trackable: JournalTrackable

    var body: some View {
        let isOn = journal.prefs.isEnabled(trackable.id)
        SteelSwitchLine(id: trackable.id, name: trackable.label, isOn: isOn) { wanted in Task { await journal.setTrackableEnabled(trackable.id, wanted) } }
    }
}

/// A line that turns: the whole of it answers.
struct SteelSwitchLine: View {
    let id: String
    let name: String
    var note: String?
    var isInked = false
    let isOn: Bool
    let turn: (Bool) -> Void

    var body: some View {
        let sign = SteelSignals.mark(id)
        Toggle(isOn: Binding(get: { isOn }, set: turn)) {
            HStack(spacing: 14) {
                SteelEngraving(mark: sign.mark, ink: sign.ink, isLit: isOn, size: 30, isInked: isInked).frame(width: 36)
                VStack(alignment: .leading, spacing: 0) {
                    Text(name).font(SteelType.row).tracking(-0.4)
                    if let note { Text(note).font(SteelType.font(13, relativeTo: .subheadline)).foregroundStyle(SharpitColor.slate) }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .toggleStyle(.steel)
        .frame(minHeight: 52)
    }
}
