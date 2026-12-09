import Combine
import Foundation

/// Loads dashboard data and owns transient statistics UI state.
@MainActor
final class StatisticsViewModel: ObservableObject {
  private(set) var dashboardData: StatisticsDashboard = .empty
  private(set) var isLoading = false
  private(set) var hasLoaded = false
  private(set) var loadError: String?
#if DEBUG
  var debugPreviewEnabled = false {
    didSet {
      guard oldValue != debugPreviewEnabled else { return }
      objectWillChange.send()
    }
  }
#endif

  func refresh(statisticsStore: StatisticsStore) async {
    let showInitialLoading = !hasLoaded
    if showInitialLoading, !isLoading {
      isLoading = true
      objectWillChange.send()
    }

    let nextDashboard = await statisticsStore.dashboardData()

    let nextError: String?
    let resolvedDashboard: StatisticsDashboard
    if let nextDashboard {
      resolvedDashboard = nextDashboard
      nextError = nil
    } else {
      resolvedDashboard = dashboardData
      nextError = "Statistics are temporarily unavailable."
    }

    let didChange =
      isLoading != false ||
      hasLoaded != true ||
      loadError != nextError ||
      dashboardData != resolvedDashboard

    isLoading = false
    hasLoaded = true
    loadError = nextError
    dashboardData = resolvedDashboard

    if didChange {
      objectWillChange.send()
    }
  }
}
