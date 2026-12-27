import Foundation
import Metal
import simd
import Testing
@testable import Sharpit

/// The poses are judged where they are made (`scripts/animation`: collisions, joints, contacts, smoothness).
/// Here the app is held to the same arithmetic, and to play them without a corner.
@Suite struct MannequinSkeletonTests {
    private struct Reference: Decodable {
        let motion: String
        let frame: Int
        let frames: Int
        let points: [[Float]]
        let grips: [[Float]]
        let axes: [[Float]]
    }

    @Test func theAppFoldsTheBodyAsTheAnimationScriptsDo() throws {
        let url = try #require(Bundle.allBundles.lazy.compactMap { $0.url(forResource: "mannequin-poses", withExtension: "json") }.first)
        let references = try JSONDecoder().decode([Reference].self, from: Data(contentsOf: url)), body = try #require(MannequinBody.of(.man))
        #expect(references.count >= 8)
        for reference in references {
            let motion = try #require(ExerciseMotionLibrary.file.motions[reference.motion])
            let pose = try #require(body.pose(motion, at: Double(reference.frame) / Double(reference.frames)))
            #expect(pose.moves.count == reference.points.count)
            for (index, move) in pose.moves.enumerated() {
                let away = simd_distance(move.place([0.1, 1, 0.1]), Mannequin.vector(reference.points[index]))
                #expect(away < 0.004, "\(reference.motion) at \(reference.frame): \(MannequinSkeleton.Bone(rawValue: index).map(String.init(describing:)) ?? "?") is \(away) m off")
            }
            for hand in 0..<2 {
                #expect(simd_distance(pose.grips[hand].at, Mannequin.vector(reference.grips[hand])) < 0.004)
                #expect(simd_distance(pose.grips[hand].axis, Mannequin.vector(reference.axes[hand])) < 0.02)
            }
        }
    }

    @Test(arguments: SteelHumanShape.allCases) func aRepetitionHasNoCorner(_ shape: SteelHumanShape) throws {
        let body = try #require(MannequinBody.of(shape))
        let watched: [MannequinSkeleton.Bone] = [.head, .handL, .handR, .footL, .footR, .foreArmL, .shinR]
        for (name, motion) in ExerciseMotionLibrary.file.motions {
            let frames = try #require(motion.frames)
            // Four pictures a stored frame, past the end of the loop and into the next one.
            let steps = frames * 4, places = try (0...(steps + 4)).map { step in
                let pose = try #require(body.pose(motion, at: Double(step) / Double(steps)), "\(name)")
                return watched.map(pose.joint)
            }
            for bone in watched.indices {
                let hops = (1..<places.count).map { simd_distance(places[$0][bone], places[$0 - 1][bone]) }
                #expect(hops.allSatisfy { $0 < 0.09 }, "\(name): \(watched[bone]) jumps")
                for step in 1..<hops.count { #expect(abs(hops[step] - hops[step - 1]) < 0.02, "\(name): \(watched[bone]) stumbles at \(step)") }
            }
        }
    }

    @Test(arguments: SteelHumanShape.allCases) func nothingSinksUnderTheFloorAndLimbsKeepTheirLength(_ shape: SteelHumanShape) throws {
        let body = try #require(MannequinBody.of(shape))
        let limbs: [(MannequinSkeleton.Bone, MannequinSkeleton.Bone)] = [(.upperArmL, .foreArmL), (.foreArmL, .handL), (.thighR, .shinR), (.shinR, .footR)]
        for (name, motion) in ExerciseMotionLibrary.file.motions {
            for step in 0..<12 {
                let pose = try #require(body.pose(motion, at: Double(step) / 12))
                for bone in MannequinSkeleton.Bone.allCases.prefix(27) { #expect(pose.joint(bone).y > -0.01, "\(name): \(bone) under the floor") }
                for (from, to) in limbs {
                    let length = simd_distance(pose.joint(from), pose.joint(to)), rest = simd_distance(pose.rest(from), pose.rest(to))
                    #expect(abs(length - rest) < 0.002, "\(name): \(from) stretches")
                }
            }
        }
    }

    /// What carries the body does not pivot where it stands: a push-up once turned its hands by 112 degrees.
    @Test(arguments: SteelHumanShape.allCases) func aPlantedHandOrFootNeitherTurnsNorSlides(_ shape: SteelHumanShape) throws {
        let body = try #require(MannequinBody.of(shape))
        let planted: [(String, [MannequinSkeleton.Bone])] = [
            ("push-up", [.handL, .handR]), ("handstand-push-up", [.handL, .handR]), ("wall-push-up", [.handL, .handR]), ("bench-dip", [.handL, .handR]),
            ("quadruped-hip-extension", [.handL, .handR]), ("mountain-climber", [.handL, .handR]), ("bulgarian-split-squat", [.toesL, .footR]),
        ]
        for (name, bones) in planted {
            let motion = try #require(ExerciseMotionLibrary.file.motions[name])
            let poses = try (0..<24).map { try #require(body.pose(motion, at: Double($0) / 24)) }
            for bone in bones {
                func axes(_ pose: MannequinPose) -> [SIMD3<Float>] {
                    let move = pose.moves[bone.rawValue], origin = move.place(.zero)
                    return [SIMD3<Float>(1, 0, 0), [0, 1, 0], [0, 0, 1]].map { move.place($0) - origin }
                }
                let first = axes(poses[0])
                for pose in poses {
                    let turned = zip(axes(pose), first).map { acos(min(1, simd_dot($0, $1))) * 180 / .pi }.max() ?? 0
                    #expect(turned < 16, "\(name): \(bone) turns by \(turned) degrees")
                    #expect(simd_distance(pose.joint(bone), poses[0].joint(bone)) < 0.04, "\(name): \(bone) slides")
                }
            }
        }
    }

    @Test func whatIsHeldIsInTheHand() throws {
        let body = try #require(MannequinBody.of(.man))
        for (name, motion) in ExerciseMotionLibrary.file.motions where motion.props.contains(where: { $0.kind == .barbell && $0.grip == nil }) {
            for step in 0..<8 {
                let pose = try #require(body.pose(motion, at: Double(step) / 8)), apart = pose.grips[1].at - pose.grips[0].at
                // Both hands close on one straight bar, whatever the point of the repetition.
                #expect(pose.grips.allSatisfy { abs(simd_dot($0.axis, simd_normalize(apart))) > 0.93 }, "\(name): a hand is across its bar")
            }
        }
        let press = try #require(ExerciseMotionLibrary.file.motions["bench-press"]), low = try #require(body.pose(press, at: 0.5))
        #expect((low.turn(.chest).act([1, 0, 0])).y > 0.7, "a bench press looks at the ceiling")
        let pushUp = try #require(ExerciseMotionLibrary.file.motions["push-up"]), down = try #require(body.pose(pushUp, at: 0.5))
        #expect((down.turn(.chest).act([1, 0, 0])).y < -0.7, "a push-up looks at the floor")
    }

    // What the biomechanics review (docs/adr/0088) asked of the poses it checked, asked of the ones the app plays.
    @Test func aStandingLegAndAPlankAreStraight() throws {
        let body = try #require(MannequinBody.of(.man))
        let held: [(String, Double)] = [("barbell-curl", 0), ("lateral-raise", 0.5), ("neck-stretch", 0), ("overhead-press", 0.5), ("deadlift", 0.5), ("plank", 0)]
        for (name, phase) in held {
            let motion = try #require(ExerciseMotionLibrary.file.motions[name])
            let pose = try #require(body.pose(motion, at: phase))
            for (hip, knee, ankle) in [(MannequinSkeleton.Bone.thighL, .shinL, .footL), (.thighR, .shinR, .footR)] as [(MannequinSkeleton.Bone, MannequinSkeleton.Bone, MannequinSkeleton.Bone)] {
                let thigh = simd_normalize(pose.joint(knee) - pose.joint(hip)), shin = simd_normalize(pose.joint(ankle) - pose.joint(knee))
                #expect(simd_dot(thigh, shin) > 0.94, "\(name): \(knee) is bent")
            }
        }
    }

    // The athlete zoomed in and found fingers through the bar and elbows bent under a lockout (2026-12-26).
    @Test(arguments: SteelHumanShape.allCases) func aClosedHandWrapsItsBarAndGoesThroughNothing(_ shape: SteelHumanShape) throws {
        let hands = try #require(MannequinHands(shape)), mesh = try #require(SteelHumanMesh.of(shape)), body = try #require(MannequinBody.of(shape))
        let length = SteelHumanMesh.pointCount * SteelHumanMesh.stride, made = UnsafeMutableRawPointer.allocate(byteCount: length, alignment: 16)
        defer { made.deallocate() }
        func place(_ index: Int) -> SIMD3<Float> {
            let at = made + index * SteelHumanMesh.stride
            let file = SIMD3(Float(at.load(as: Int16.self)), Float(at.load(fromByteOffset: 2, as: Int16.self)), Float(at.load(fromByteOffset: 4, as: Int16.self))) * SteelHumanMesh.step
            return SIMD3(file.z, file.y + 0.858, -file.x) * MannequinSkeleton.scale
        }
        for (name, radius) in [("goblet-squat", Float(0.015)), ("barbell-row", 0.02), ("pull-up", 0.025), ("dip", 0.03)] {
            let motion = try #require(ExerciseMotionLibrary.file.motions[name]), pose = try #require(body.pose(motion, at: 0))
            #expect(motion.grip == [radius, radius])
            made.copyMemory(from: mesh.points.contents(), byteCount: length)
            for side in 0..<2 {
                hands.put(on: made, side: side, shape: MannequinHands.shape(.closed, radius: radius))
                let hand = pose.moves[(side == 0 ? MannequinSkeleton.Bone.handL : .handR).rawValue], grip = pose.grips[side]
                // Along the handle under the palm; the wrist and the forearm are not part of the hold.
                let away = hands.points(side: side).compactMap { index -> Float? in
                    let offset = hand.place(place(index)) - grip.at, along = simd_dot(offset, grip.axis)
                    let distance = simd_length(offset - grip.axis * along)
                    return abs(along) < 0.05 && distance < 0.09 ? distance : nil
                }
                #expect((away.min() ?? 0) > radius - 0.002, "\(name): the hand is \(away.min() ?? 0) m from the middle of its handle")
                #expect(away.count { $0 < radius + 0.004 } > 150, "\(name): the hand hardly touches its handle")
            }
        }
    }

    @Test(arguments: SteelHumanShape.allCases) func anArmMeantStraightIsStraight(_ shape: SteelHumanShape) throws {
        let body = try #require(MannequinBody.of(shape))
        let held: [(String, Double)] = [("overhead-press", 0.5), ("pull-up", 0), ("hanging-leg-raise", 0), ("overhead-press-dumbbell", 0.5), ("overhead-press-band", 0.5), ("deadlift", 0.5)]
        for (name, phase) in held {
            let motion = try #require(ExerciseMotionLibrary.file.motions[name])
            let pose = try #require(body.pose(motion, at: phase))
            for (shoulder, elbow, hand) in [(MannequinSkeleton.Bone.upperArmL, .foreArmL, .handL), (.upperArmR, .foreArmR, .handR)] as [(MannequinSkeleton.Bone, MannequinSkeleton.Bone, MannequinSkeleton.Bone)] {
                let upper = simd_normalize(pose.joint(elbow) - pose.joint(shoulder)), lower = simd_normalize(pose.joint(hand) - pose.joint(elbow))
                #expect(simd_dot(upper, lower) > 0.8, "\(name): the arm is bent")
            }
        }
    }

    @Test func aMedicineBallIsHeldAndAWallSitStaysDown() throws {
        let body = try #require(MannequinBody.of(.man)), sit = try #require(ExerciseMotionLibrary.file.motions["wall-sit"])
        for step in 0..<24 {
            for name in ["medicine-ball-slam", "medicine-ball-chest-pass"] {
                let motion = try #require(ExerciseMotionLibrary.file.motions[name])
                let pose = try #require(body.pose(motion, at: Double(step) / 24))
                #expect(simd_distance(pose.grips[0].at, pose.grips[1].at) < 0.4, "\(name): the hands let go of the ball at \(step)")
            }
            let pose = try #require(body.pose(sit, at: Double(step) / 24))
            #expect(pose.joint(.footL).y < 0.14 && pose.joint(.footR).y < 0.14, "a wall sit is held on both feet")
        }
    }

    @Test func aBodyAtItsFullReachStaysInThePicture() {
        for (name, motion) in ExerciseMotionLibrary.file.motions {
            let (middle, radius) = Mannequin.bounds(motion)
            #expect(radius > 0.45 && radius < 2.6, "\(name) is \(radius) m wide")
            #expect(Mannequin.reach(motion).allSatisfy { simd_distance($0, middle) <= radius + 0.01 }, "\(name) leaves its frame")
        }
    }

    @Test func aPictureCutsNothing() {
        for (name, motion) in ExerciseMotionLibrary.file.motions {
            let (target, from) = Mannequin.framing(motion, from: [0.7, 0.4, 1.6], fieldOfView: 40), back = simd_normalize(from - target)
            let corner: Float = tan(20 * Float.pi / 180) * Float(2).squareRoot()
            for point in Mannequin.reach(motion) {
                let offset: SIMD3<Float> = point - from
                let depth: Float = -simd_dot(offset, back)
                let aside: Float = simd_length(offset + back * depth)
                // Within the corners of the square at least; the sides are what the camera is set by.
                #expect(aside / depth < corner, "\(name) is cut")
            }
        }
    }
}
