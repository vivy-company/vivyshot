import Combine
import Foundation

/// Loads dashboard data and owns transient statistics UI state.
@MainActor
final class StatisticsViewModel: ObservableObject {
  enum LoadState: Equatable {
    case idle
    case loadingInitial
    case loaded(StatisticsDashboard)
    case failed(message: String, fallback: StatisticsDashboard)
  }

  private(set) var loadState: LoadState = .idle

  var dashboardData: StatisticsDashboard {
    switch loadState {
    case .idle, .loadingInitial:
      return .empty
    case .loaded(let dashboard):
      return dashboard
    case .failed(_, let fallback):
      return fallback
    }
  }

  var isLoading: Bool {
    loadState == .loadingInitial
  }

  var hasLoaded: Bool {
    switch loadState {
    case .loaded, .failed:
      return true
    case .idle, .loadingInitial:
      return false
    }
  }

  var loadError: String? {
    if case .failed(let message, _) = loadState {
      return message
    }
    return nil
  }

#if DEBUG
  var debugPreviewEnabled = false {
    didSet {
      guard oldValue != debugPreviewEnabled else { return }
      objectWillChange.send()
    }
  }
#endif

  func refresh(statisticsStore: StatisticsStore) async {
    if loadState == .idle {
      transition(to: .loadingInitial)
    }

    let nextState: LoadState
    if let dashboard = await statisticsStore.dashboardData() {
      nextState = .loaded(dashboard)
    } else {
      nextState = .failed(message: "Statistics are temporarily unavailable.", fallback: dashboardData)
    }
    transition(to: nextState)
  }

  private func transition(to nextState: LoadState) {
    guard loadState != nextState else {
      return
    }
    loadState = nextState
    objectWillChange.send()
  }
}
