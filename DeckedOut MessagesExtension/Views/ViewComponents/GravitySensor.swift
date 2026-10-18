//
//  GravitySensor.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 10/13/26.
//

import CoreMotion

/// The phone's one motion manager, shared by everything that leans with the phone: here the foil on
/// card backs (`CardTilt`), and in PocketPoker the metal on its priciest chips too. An app is meant
/// to have only one; a second one can slow the readings of both.
///
/// The sensors run while anyone is listening, 30 readings a second, and stop when the last listener
/// goes. Each listener decides for itself when it wants them and what it makes of a reading.
///
/// Main thread only; the readings arrive on the main queue too.
final class GravitySensor {
    static let shared = GravitySensor()

    private let manager = CMMotionManager()
    private var listeners: [ObjectIdentifier: (CMDeviceMotion) -> Void] = [:]

    private init() {}

    /// False in the Simulator and on a Mac, where nothing is ever heard.
    var isAvailable: Bool { manager.isDeviceMotionAvailable }

    func isListening(_ listener: AnyObject) -> Bool {
        listeners[ObjectIdentifier(listener)] != nil
    }

    /// Hands `listener` each of the phone's readings, until it stops listening: gravity for which
    /// way is down, the attitude for how the phone has turned.
    func listen(_ listener: AnyObject, _ read: @escaping (CMDeviceMotion) -> Void) {
        listeners[ObjectIdentifier(listener)] = read
        guard !manager.isDeviceMotionActive, manager.isDeviceMotionAvailable else { return }
        manager.deviceMotionUpdateInterval = 1.0 / 30
        manager.startDeviceMotionUpdates(to: .main) { motion, _ in
            guard let motion else { return }
            // A copy, so a listener that stops listening on hearing it doesn't upset the round.
            for read in GravitySensor.shared.listeners.values { read(motion) }
        }
    }

    func stopListening(_ listener: AnyObject) {
        listeners[ObjectIdentifier(listener)] = nil
        if listeners.isEmpty, manager.isDeviceMotionActive {
            manager.stopDeviceMotionUpdates()
        }
    }
}
