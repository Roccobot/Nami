import Foundation
import NamiConvertCore

/// The modules of the converter that change the picture under the marks, always in the same order.
public struct Adjustments: Equatable, Codable, Sendable {
    public static let kinds: [ActionKind] = [.noiseReduction, .exposure, .curves, .vibrance, .grayscale, .unsharpMask, .addNoise]

    /// One for each kind, in their order. A module that is off keeps its values.
    public private(set) var steps: [ActionStep]

    /// The steps as they are at first: always the same ones, so that two untouched sets are equal.
    private static let untouched = kinds.map { ActionStep($0, isEnabled: false) }

    public init() { steps = Self.untouched }

    /// The modules that are on.
    public var active: [ActionStep] { steps.filter(\.isEnabled) }

    public subscript(kind: ActionKind) -> ActionStep {
        get { steps.first { $0.kind == kind } ?? ActionStep(kind, isEnabled: false) }
        set {
            guard newValue.kind == kind, let i = steps.firstIndex(where: { $0.kind == kind }) else { return }
            steps[i] = newValue
        }
    }
}
