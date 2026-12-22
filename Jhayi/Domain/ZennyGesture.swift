import Foundation

/// Zenny's gestures, written pose to pose the way an animator blocks a scene. Each key lists only what changes and
/// holds until a later key changes it; the springs in `ZennyMotion` supply the movement between keys.
struct ZennyGesture: Sendable {
    struct Key: Sendable {
        let time: Double
        let pose: [ZennyChannel: Double]

        init(_ time: Double, _ pose: [ZennyChannel: Double]) {
            self.time = time
            self.pose = pose
        }
    }

    let length: Double
    let keys: [Key]
    /// When confetti sparks fly, if they do.
    var sparksAt: Double?
    /// When the sprout flicks by itself, if it does.
    var flicksSproutAt: Double?
}

extension ZennyGesture {
    static let wave = ZennyGesture(length: 2.3, keys: [
        Key(0, [.rightOut: 200, .rightHeight: 640, .squash: 0.05, .tilt: -3, .leftBrow: 0.5, .rightBrow: 0.5]),
        Key(0.14, [
            .rightOut: 318, .rightHeight: 268, .rightTurn: 14, .tilt: 9, .squash: -0.05, .lean: -2.5, .smile: 1,
            .mouthOpen: 0.75, .leftBrow: 1, .rightBrow: 1, .eyeWiden: 0.3
        ]),
        Key(0.42, [.rightOut: 292, .rightTurn: -26]),
        Key(0.64, [.rightOut: 338, .rightTurn: 28]),
        Key(0.86, [.rightOut: 292, .rightTurn: -26]),
        Key(1.08, [.rightOut: 338, .rightTurn: 28]),
        Key(1.3, [.rightOut: 292, .rightTurn: -22, .joy: 1]),
        Key(1.52, [.rightOut: 334, .rightTurn: 24]),
        Key(1.8, [.rightOut: 310, .rightTurn: 0, .mouthOpen: 0.2, .joy: 0, .eyeWiden: 0])
    ])

    static let cheer = ZennyGesture(length: 2.7, keys: [
        Key(0, [
            .squash: 0.2, .headY: 16, .leftOut: 150, .rightOut: 150, .leftHeight: 640, .rightHeight: 640,
            .joy: 0.3, .leftBrow: -0.3, .rightBrow: -0.3
        ]),
        Key(0.2, [
            .hop: 92, .squash: -0.16, .headY: -14, .leftOut: 296, .rightOut: 296, .leftHeight: 206,
            .rightHeight: 206, .joy: 1, .smile: 1, .mouthOpen: 1, .leftBrow: 1, .rightBrow: 1, .blush: 0.8
        ]),
        Key(0.46, [.hop: 0, .squash: 0.05]),
        Key(0.58, [.squash: 0.17, .headY: 14, .leftHeight: 250, .rightHeight: 250]),
        Key(0.76, [.hop: 66, .squash: -0.13, .headY: -12, .leftHeight: 186, .rightHeight: 186, .tilt: 6]),
        Key(1, [.hop: 0]),
        Key(1.1, [.squash: 0.14, .headY: 10, .leftHeight: 240, .rightHeight: 240]),
        Key(1.28, [
            .squash: 0, .headY: 0, .leftHeight: 205, .rightHeight: 205, .leftOut: 316, .rightOut: 316, .tilt: -6
        ]),
        Key(1.55, [.tilt: 6, .leftOut: 284, .rightOut: 284]),
        Key(1.85, [.tilt: 0, .mouthOpen: 0.5, .joy: 0.9]),
        Key(2.15, [
            .joy: 0, .mouthOpen: 0.1, .blush: 0.4, .leftOut: 172, .rightOut: 172, .leftHeight: 618,
            .rightHeight: 618
        ])
    ], sparksAt: 0.3)

    static let stretch = ZennyGesture(length: 4.1, keys: [
        Key(0, [.headY: 12, .lids: 0.5, .leftBrow: -0.2, .rightBrow: -0.2, .smile: 0.2]),
        Key(0.5, [.leftOut: 250, .rightOut: 250, .leftHeight: 400, .rightHeight: 400, .headY: 6, .lids: 0.7]),
        Key(1, [
            .squash: -0.13, .headY: -14, .tilt: 9, .lean: 3, .leftOut: 282, .rightOut: 270, .leftHeight: 176,
            .rightHeight: 156, .leftTurn: -20, .rightTurn: 20, .lids: 1, .mouthOpen: 1, .mouthWidth: -0.45,
            .leftBrow: 1, .rightBrow: 1, .worry: 0.7, .pitch: -0.6
        ]),
        Key(1.9, [.tilt: -7, .lean: -3, .leftHeight: 160, .rightHeight: 180]),
        Key(2.6, [
            .squash: 0.1, .headY: 14, .leftOut: 190, .rightOut: 190, .leftHeight: 610, .rightHeight: 610,
            .leftTurn: 0, .rightTurn: 0, .mouthOpen: 0, .mouthWidth: 0, .worry: 0, .leftBrow: 0, .rightBrow: 0,
            .pitch: 0.3, .tilt: 0, .lean: 0, .lids: 0.6
        ]),
        Key(3, [.squash: 0, .headY: 0, .lids: 0, .smile: 0.9, .pitch: 0]),
        Key(3.15, [.tilt: 5]),
        Key(3.3, [.tilt: -5]),
        Key(3.45, [.tilt: 0])
    ])

    static let giggle = ZennyGesture(length: 1.9, keys: [
        Key(0, [
            .squash: 0.13, .eyeWiden: 1, .leftBrow: 1, .rightBrow: 1, .mouthOpen: 0.5, .mouthWidth: -0.4,
            .headY: 10, .pitch: -0.2
        ]),
        Key(0.2, [
            .squash: -0.06, .eyeWiden: 0, .joy: 1, .smile: 1, .mouthOpen: 0.8, .mouthWidth: 0, .leftOut: 66,
            .rightOut: 66, .leftHeight: 548, .rightHeight: 548, .blush: 1, .headY: 0, .tilt: 7, .leftBrow: 0.5,
            .rightBrow: 0.5
        ]),
        Key(0.34, [.squash: 0.05, .shrug: 14, .tilt: 9]),
        Key(0.46, [.squash: -0.03, .shrug: 0, .tilt: 5]),
        Key(0.58, [.squash: 0.05, .shrug: 14, .tilt: 9]),
        Key(0.7, [.squash: -0.03, .shrug: 0, .tilt: -3]),
        Key(0.82, [.squash: 0.05, .shrug: 14, .tilt: -8]),
        Key(0.94, [.squash: -0.03, .shrug: 0]),
        Key(1.06, [.squash: 0.04, .shrug: 12, .tilt: -5]),
        Key(1.2, [.squash: 0, .shrug: 0, .tilt: 0, .mouthOpen: 0.3]),
        Key(1.5, [.joy: 0, .mouthOpen: 0, .blush: 0.3])
    ])

    static let bow = ZennyGesture(length: 3.9, keys: [
        Key(0, [
            .leftOut: 27, .rightOut: 27, .leftHeight: 528, .rightHeight: 528, .leftTurn: 82, .rightTurn: 82,
            .headY: -5, .smile: 0.7
        ]),
        Key(0.75, [.lids: 1, .headY: 44, .pitch: 1, .squash: 0.07, .shrug: -6]),
        Key(2.1, [.headY: 0, .pitch: 0, .squash: 0, .shrug: 0]),
        Key(2.45, [.lids: 0, .smile: 1, .leftBrow: 0.5, .rightBrow: 0.5]),
        Key(3.1, [.leftOut: 172, .rightOut: 172, .leftHeight: 618, .rightHeight: 618, .leftTurn: 0, .rightTurn: 0])
    ])

    static let lookAround = ZennyGesture(length: 3.2, keys: [
        Key(0, [.gazeX: -1, .gazeY: -0.15]),
        Key(0.12, [.yaw: -1, .headX: -8, .tilt: -4, .lean: -1.5, .leftBrow: 0.6]),
        Key(1.25, [.gazeX: 1]),
        Key(1.35, [.pitch: 0.25]),
        Key(1.45, [.yaw: 1, .headX: 8, .tilt: 4, .lean: 1.5, .leftBrow: 0, .rightBrow: 0.7, .pitch: 0]),
        Key(2.5, [.gazeX: 0, .gazeY: 0]),
        Key(2.6, [.yaw: 0, .headX: 0, .tilt: 0, .lean: 0, .rightBrow: 0, .smile: 0.8])
    ])

    static let curious = ZennyGesture(length: 2.5, keys: [
        Key(0, [.gazeX: 0.3, .gazeY: -0.3]),
        Key(0.1, [
            .tilt: 14, .headX: 8, .yaw: 0.25, .leftBrow: 1, .rightBrow: -0.35, .smile: 0.25, .mouthWidth: -0.35,
            .eyeWiden: 0.35, .lean: 1.5
        ]),
        Key(1.2, [.tilt: -12, .headX: -8, .yaw: -0.25, .gazeX: -0.3, .leftBrow: -0.35, .rightBrow: 1, .lean: -1.5]),
        Key(2, [
            .tilt: 0, .headX: 0, .yaw: 0, .gazeX: 0, .gazeY: 0, .leftBrow: 0.5, .rightBrow: 0.5, .smile: 0.9,
            .mouthWidth: 0, .eyeWiden: 0, .lean: 0
        ])
    ])

    static let scratch = ZennyGesture(length: 2.5, keys: [
        Key(0, [.tilt: -8, .gazeX: -0.5, .gazeY: -0.6, .leftBrow: 0.4, .rightBrow: -0.2, .smile: 0.3]),
        Key(0.12, [.leftOut: 232, .leftHeight: 190, .leftTurn: 26, .headX: 6, .lids: 0.15]),
        Key(0.55, [.leftOut: 212, .leftHeight: 172, .tilt: -11]),
        Key(0.7, [.leftOut: 234, .leftHeight: 192, .tilt: -8]),
        Key(0.85, [.leftOut: 212, .leftHeight: 172, .tilt: -11]),
        Key(1, [.leftOut: 234, .leftHeight: 192, .tilt: -8]),
        Key(1.15, [.leftOut: 212, .leftHeight: 172, .tilt: -11]),
        Key(1.3, [.leftOut: 234, .leftHeight: 192, .tilt: -8]),
        Key(1.6, [
            .gazeX: 0, .gazeY: 0, .leftTurn: 0, .leftOut: 172, .leftHeight: 618, .headX: 0, .tilt: 3,
            .smile: 0.9
        ])
    ])

    static let checkSprout = ZennyGesture(length: 2.4, keys: [
        Key(0, [.gazeY: -1]),
        Key(0.12, [
            .pitch: -0.8, .headY: -6, .leftBrow: 1, .rightBrow: 1, .eyeWiden: 0.3, .smile: 0.3,
            .mouthWidth: -0.3
        ]),
        Key(0.6, [.tilt: 7]),
        Key(0.85, [.tilt: -7]),
        Key(1.1, [.tilt: 5]),
        Key(1.4, [.tilt: 0]),
        Key(1.7, [.gazeY: 0, .pitch: 0, .headY: 0, .smile: 1, .eyeWiden: 0, .mouthWidth: 0, .joy: 0.9]),
        Key(2.15, [.joy: 0])
    ], flicksSproutAt: 0.55)

    static let startle = ZennyGesture(length: 1.5, keys: [
        Key(0, [
            .hop: 34, .squash: -0.12, .headY: -14, .eyeWiden: 1, .lids: 0, .leftBrow: 1, .rightBrow: 1,
            .mouthOpen: 0.45, .mouthWidth: -0.55, .leftOut: 200, .rightOut: 200, .leftHeight: 500,
            .rightHeight: 500, .tilt: 0
        ]),
        Key(0.16, [.hop: 0]),
        Key(0.28, [.squash: 0.1, .headY: 6]),
        Key(0.45, [.squash: 0, .headY: 0, .gazeX: -0.8]),
        Key(0.7, [.gazeX: 0.8]),
        Key(0.95, [.gazeX: 0, .eyeWiden: 0, .mouthOpen: 0, .mouthWidth: 0, .smile: 0.8])
    ])

    /// What he gets up to when left alone. Looking about and tilting his head are listed twice, so they are likelier.
    static let idle: [ZennyGesture] = [
        .lookAround, .curious, .scratch, .checkSprout, .lookAround, .stretch, .curious, .wave
    ]
}
