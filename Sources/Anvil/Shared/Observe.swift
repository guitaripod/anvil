import Observation

/// Runs `apply` now and again whenever an observable value it read changes. Capture `self` weakly: once `apply` reads nothing, the observation ends.
@MainActor
func observeChanges(_ apply: @escaping @MainActor () -> Void) {
    withObservationTracking {
        apply()
    } onChange: {
        Task { @MainActor in observeChanges(apply) }
    }
}
