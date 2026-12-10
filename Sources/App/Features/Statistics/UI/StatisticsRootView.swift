import AppKit

@MainActor
final class StatisticsRootContentView: NSView {
  let contentStack = NSStackView()

  init() {
    super.init(frame: .zero)
    translatesAutoresizingMaskIntoConstraints = false
    contentStack.orientation = .vertical
    contentStack.alignment = .leading
    contentStack.spacing = 18
    contentStack.translatesAutoresizingMaskIntoConstraints = false
    addSubview(contentStack)

    NSLayoutConstraint.activate([
      contentStack.leadingAnchor.constraint(equalTo: leadingAnchor),
      contentStack.trailingAnchor.constraint(equalTo: trailingAnchor),
      contentStack.topAnchor.constraint(equalTo: topAnchor),
      contentStack.bottomAnchor.constraint(equalTo: bottomAnchor),
    ])
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
  }

  func render(
    viewModel: StatisticsViewModel,
    storeManager: StoreManager,
    localizer: AppLocalizer,
    accentColor: NSColor,
    presentation: StatisticsViewController.Presentation,
    hasFullAccess: Bool,
    selectedRange: StatisticsGraphRange,
    selectedDetailRange: StatisticsGraphRange,
    onSelectRange: @escaping (StatisticsGraphRange) -> Void,
    onSelectDetailRange: @escaping (StatisticsGraphRange) -> Void,
    onUpgrade: @escaping () -> Void,
    onToggleDebugPreview: @escaping () -> Void
  ) {
    for subview in contentStack.arrangedSubviews {
      contentStack.removeArrangedSubview(subview)
      subview.removeFromSuperview()
    }

    let dashboardPresentation = StatisticsDashboardPresentation(dashboardData: viewModel.dashboardData)
    let effectiveSelectedRange: StatisticsGraphRange = hasFullAccess ? selectedRange : .sevenDays

    if presentation == .settings {
      addSection(makeHeaderSection(
        viewModel: viewModel,
        storeManager: storeManager,
        localizer: localizer,
        accentColor: accentColor,
        hasFullAccess: hasFullAccess
      ))
    }

    #if DEBUG
    if viewModel.debugPreviewEnabled && !storeManager.canUse(.statistics) {
      addSection(makeDebugPreviewBanner(localizer: localizer, onHide: onToggleDebugPreview))
    }
    #endif

    addSection(makeStatsLiteSection(
      viewModel: viewModel,
      dashboardPresentation: dashboardPresentation,
      localizer: localizer
    ))

    addSection(makeActivitySection(
      dashboardPresentation: dashboardPresentation,
      localizer: localizer,
      accentColor: accentColor,
      hasFullAccess: hasFullAccess,
      selectedRange: selectedRange,
      effectiveSelectedRange: effectiveSelectedRange,
      onSelectRange: onSelectRange
    ))

    if hasFullAccess {
      addSection(makeHabitsSection(viewModel: viewModel, localizer: localizer))
      for metric in [StatisticsOverviewMetric.screenshots, .recordings, .recordingTime, .storage] {
        addSection(makeMetricDetailSection(
          metric: metric,
          dashboardData: viewModel.dashboardData,
          selectedDetailRange: selectedDetailRange,
          accentColor: accentColor,
          localizer: localizer,
          onSelectDetailRange: onSelectDetailRange
        ))
      }
      addSection(makeMilestonesSection(
        viewModel: viewModel,
        dashboardPresentation: dashboardPresentation,
        localizer: localizer
      ))
    } else {
      addSection(makeHistoryInsightsSection(
        viewModel: viewModel,
        dashboardPresentation: dashboardPresentation,
        localizer: localizer,
        accentColor: accentColor,
        onUpgrade: onUpgrade,
        onToggleDebugPreview: onToggleDebugPreview
      ))
    }
  }

  private func addSection(_ section: NSView) {
    contentStack.addArrangedSubview(section)
    section.widthAnchor.constraint(equalTo: contentStack.widthAnchor).isActive = true
  }

  private func makeHeaderSection(
    viewModel: StatisticsViewModel,
    storeManager: StoreManager,
    localizer: AppLocalizer,
    accentColor: NSColor,
    hasFullAccess: Bool
  ) -> NSView {
    let topRow = NSStackView()
    topRow.orientation = .horizontal
    topRow.alignment = .top
    topRow.spacing = 14
    topRow.translatesAutoresizingMaskIntoConstraints = false

    let icon = AppKitUI.makeSymbolImageView("chart.bar.xaxis", pointSize: 19, weight: .semibold, tintColor: accentColor)
    NSLayoutConstraint.activate([
      icon.widthAnchor.constraint(equalToConstant: 32),
      icon.heightAnchor.constraint(equalToConstant: 32),
    ])

    let titleRow = NSStackView()
    titleRow.orientation = .horizontal
    titleRow.alignment = .centerY
    titleRow.spacing = 8
    titleRow.translatesAutoresizingMaskIntoConstraints = false
    titleRow.addArrangedSubview(AppKitUI.makeLabel(localizer.string("Statistics"), font: .systemFont(ofSize: 16, weight: .semibold)))

    if let badgeTitle = currentBadgeTitle(viewModel: viewModel, storeManager: storeManager) {
      titleRow.addArrangedSubview(
        StoreBadgeChipView(
          title: badgeTitle,
          prominence: currentBadgeProminence(viewModel: viewModel, storeManager: storeManager)
        )
      )
    }

    let subtitle = AppKitUI.makeWrappingLabel(
      hasFullAccess
        ? localizer.string("Local capture totals, streaks, history, and milestones for this Mac.")
        : localizer.string("Today, this week, and recent capture activity stored locally on this Mac."),
      font: .systemFont(ofSize: 12),
      color: .secondaryLabelColor
    )

    let textStack = NSStackView(views: [titleRow, subtitle])
    textStack.orientation = .vertical
    textStack.alignment = .leading
    textStack.spacing = 4
    textStack.translatesAutoresizingMaskIntoConstraints = false

    topRow.addArrangedSubview(icon)
    topRow.addArrangedSubview(textStack)
    topRow.addArrangedSubview(AppKitUI.makeSpacer())

    let statusRow = NSStackView()
    statusRow.orientation = .horizontal
    statusRow.alignment = .centerY
    statusRow.spacing = 12
    statusRow.translatesAutoresizingMaskIntoConstraints = false

    if viewModel.isLoading {
      let spinner = NSProgressIndicator()
      spinner.style = .spinning
      spinner.controlSize = .small
      spinner.startAnimation(nil)
      spinner.translatesAutoresizingMaskIntoConstraints = false
      statusRow.addArrangedSubview(spinner)
    } else if let error = viewModel.loadError, viewModel.dashboardData.dailyBuckets.isEmpty {
      statusRow.addArrangedSubview(AppKitUI.makeLabel(error, font: .systemFont(ofSize: 11), color: .secondaryLabelColor))
    } else {
      let total = viewModel.dashboardData.summary.totalScreenshotsCaptured + viewModel.dashboardData.summary.totalRecordingsCompleted
      let text = total == 0
        ? localizer.string("No captures tracked yet")
        : String(format: localizer.string("%@ captures tracked locally"), total.formatted())
      statusRow.addArrangedSubview(AppKitUI.makeLabel(text, font: .systemFont(ofSize: 11), color: .secondaryLabelColor))
    }
    statusRow.addArrangedSubview(AppKitUI.makeSpacer())

    return GroupedFormSectionView(rows: [topRow, statusRow])
  }

  private func currentBadgeTitle(viewModel: StatisticsViewModel, storeManager: StoreManager) -> String? {
    #if DEBUG
    if viewModel.debugPreviewEnabled && !storeManager.canUse(.statistics) {
      return "Debug Preview"
    }
    #endif
    return storeManager.badgeTitle
  }

  private func currentBadgeProminence(viewModel: StatisticsViewModel, storeManager: StoreManager) -> StoreBadgeChipView.Prominence {
    #if DEBUG
    if viewModel.debugPreviewEnabled && !storeManager.canUse(.statistics) {
      return .free
    }
    #endif
    if storeManager.hasSupporterBadge { return .supporter }
    if storeManager.hasLifetimeUnlock { return .lifetime }
    return .free
  }

  #if DEBUG
  private func makeDebugPreviewBanner(localizer: AppLocalizer, onHide: @escaping () -> Void) -> NSView {
    let row = NSStackView()
    row.orientation = .horizontal
    row.alignment = .centerY
    row.spacing = 10
    row.translatesAutoresizingMaskIntoConstraints = false

    row.addArrangedSubview(AppKitUI.makeSymbolImageView("hammer", pointSize: 13, tintColor: .secondaryLabelColor))
    row.addArrangedSubview(AppKitUI.makeLabel(
      localizer.string("Debug preview is forcing the paid statistics UI."),
      font: .systemFont(ofSize: 12),
      color: .secondaryLabelColor
    ))
    row.addArrangedSubview(AppKitUI.makeSpacer())
    row.addArrangedSubview(ClosureButton(title: localizer.string("Hide"), onAction: onHide))
    return GroupedFormSectionView(rows: [row])
  }
  #endif

  private func makeStatsLiteSection(
    viewModel: StatisticsViewModel,
    dashboardPresentation: StatisticsDashboardPresentation,
    localizer: AppLocalizer
  ) -> NSView {
    GroupedFormSectionView(
      headerTitle: localizer.string("Current Snapshot"),
      footerText: localizer.string("Recent statistics are free. Everything is computed from local events stored on this Mac."),
      rows: [
        StatisticsMetricRowView(
          title: localizer.string("Today"),
          value: dashboardPresentation.todayAggregate.totalCaptureCount.formatted(),
          detail: StatisticsDashboardPresentation.captureMixLabel(dashboardPresentation.todayAggregate),
          systemImage: "sun.max",
          recentValues: dashboardPresentation.recentMetricValues(dayCount: 7) { Double($0.screenshotCount + $0.recordingCount) }
        ),
        StatisticsMetricRowView(
          title: localizer.string("This Week"),
          value: dashboardPresentation.currentWeekAggregate.totalCaptureCount.formatted(),
          detail: StatisticsDashboardPresentation.captureMixLabel(dashboardPresentation.currentWeekAggregate),
          systemImage: "calendar",
          recentValues: dashboardPresentation.recentMetricValues(dayCount: 7) { Double($0.screenshotCount + $0.recordingCount) }
        ),
        StatisticsMetricRowView(
          title: localizer.string("Current Streak"),
          value: StatisticsDashboardPresentation.dayCountLabel(viewModel.dashboardData.summary.currentCaptureStreakDays),
          detail: localizer.string("Consecutive active days"),
          systemImage: "flame"
        ),
        StatisticsMetricRowView(
          title: localizer.string("Active Days"),
          value: viewModel.dashboardData.summary.activeCaptureDays.formatted(),
          detail: localizer.string("Days with captures on this Mac"),
          systemImage: "checkmark.circle"
        ),
      ]
    )
  }

  private func makeActivitySection(
    dashboardPresentation: StatisticsDashboardPresentation,
    localizer: AppLocalizer,
    accentColor: NSColor,
    hasFullAccess: Bool,
    selectedRange: StatisticsGraphRange,
    effectiveSelectedRange: StatisticsGraphRange,
    onSelectRange: @escaping (StatisticsGraphRange) -> Void
  ) -> NSView {
    let headerRow = NSStackView()
    headerRow.orientation = .horizontal
    headerRow.alignment = .centerY
    headerRow.spacing = 12
    headerRow.translatesAutoresizingMaskIntoConstraints = false
    headerRow.addArrangedSubview(AppKitUI.makeLabel(localizer.string("Activity"), font: .systemFont(ofSize: 13, weight: .semibold)))
    headerRow.addArrangedSubview(AppKitUI.makeSpacer())

    if hasFullAccess {
      let ranges = StatisticsGraphRange.allCases
      let selectedIndex = ranges.firstIndex(of: selectedRange) ?? 0
      let popup = ClosurePopUpButton(titles: ranges.map(\.title), selectedIndex: selectedIndex) { index in
        guard ranges.indices.contains(index) else { return }
        onSelectRange(ranges[index])
      }
      popup.controlSize = .small
      headerRow.addArrangedSubview(popup)
    } else {
      headerRow.addArrangedSubview(
        AppKitUI.makeLabel(localizer.string("Last 7 days"), font: .systemFont(ofSize: 11, weight: .semibold), color: .secondaryLabelColor)
      )
    }

    let content: NSView
    if dashboardPresentation.hasAnyCaptureData {
      if dashboardPresentation.hasActivity(in: effectiveSelectedRange) {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false

        let chart: NSView
        if effectiveSelectedRange == .sevenDays {
          chart = StatisticsRecentActivityBarChartView(
            days: dashboardPresentation.recentActivityDays(dayCount: 7),
            accentColor: accentColor
          )
        } else {
          chart = StatisticsContributionGraphView(
            weeks: dashboardPresentation.makeGraphWeeks(range: effectiveSelectedRange),
            weekdaySymbols: StatisticsDashboardPresentation.orderedWeekdaySymbols(),
            accentColor: accentColor
          )
        }
        stack.addArrangedSubview(chart)
        chart.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true

        let summary = StatisticsActivitySummaryRowView(
          totalCaptures: dashboardPresentation.aggregate(for: effectiveSelectedRange).totalCaptureCount.formatted(),
          activeDays: dashboardPresentation.activeDayCount(in: effectiveSelectedRange).formatted(),
          busiestDay: dashboardPresentation.busiestDaySummary(in: effectiveSelectedRange)
        )
        stack.addArrangedSubview(summary)
        summary.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        content = stack
      } else {
        content = AppKitUI.makeContentUnavailableView(
          symbol: "calendar.badge.exclamationmark",
          title: localizer.string("No activity in this range"),
          description: hasFullAccess
            ? localizer.string("Try a wider range to see older capture sessions on this Mac.")
            : localizer.string("Older activity is still tracked locally. Unlock full statistics to browse longer history.")
        )
      }
    } else {
      content = AppKitUI.makeContentUnavailableView(
        symbol: "chart.xyaxis.line",
        title: localizer.string("No capture activity yet"),
        description: localizer.string("Take a screenshot or record a video, and your activity history will start building here.")
      )
    }

    let description = dashboardPresentation.dayRangeDescription(for: effectiveSelectedRange)
    let footer = hasFullAccess
      ? description
      : String(format: localizer.string("%@. Unlock full statistics for 3 months, 6 months, 1 year, and all-time history."), description)

    return GroupedFormSectionView(headerView: headerRow, footerText: footer, rows: [content])
  }

  private func makeHabitsSection(viewModel: StatisticsViewModel, localizer: AppLocalizer) -> NSView {
    GroupedFormSectionView(
      headerTitle: localizer.string("Habits"),
      footerText: localizer.string("Usage rhythm and editing pace across your capture sessions."),
      rows: [
        StatisticsMetricRowView(
          title: localizer.string("Average Screenshot Time"),
          value: StatisticsFormatting.formatDuration(viewModel.dashboardData.summary.averageScreenshotEditorCompletionDurationMS),
          detail: localizer.string("Editor entry to copy/save"),
          systemImage: "stopwatch"
        ),
        StatisticsMetricRowView(
          title: localizer.string("Current Streak"),
          value: StatisticsDashboardPresentation.dayCountLabel(viewModel.dashboardData.summary.currentCaptureStreakDays),
          detail: localizer.string("Consecutive active days"),
          systemImage: "flame"
        ),
        StatisticsMetricRowView(
          title: localizer.string("Best Streak"),
          value: StatisticsDashboardPresentation.dayCountLabel(viewModel.dashboardData.summary.bestCaptureStreakDays),
          detail: localizer.string("Personal best"),
          systemImage: "trophy"
        ),
        StatisticsMetricRowView(
          title: localizer.string("Active Days"),
          value: viewModel.dashboardData.summary.activeCaptureDays.formatted(),
          detail: localizer.string("Days with captures"),
          systemImage: "calendar"
        ),
      ]
    )
  }

  private func makeMetricDetailSection(
    metric: StatisticsOverviewMetric,
    dashboardData: StatisticsDashboard,
    selectedDetailRange: StatisticsGraphRange,
    accentColor: NSColor,
    localizer: AppLocalizer,
    onSelectDetailRange: @escaping (StatisticsGraphRange) -> Void
  ) -> NSView {
    let headerRow = NSStackView()
    headerRow.orientation = .horizontal
    headerRow.alignment = .centerY
    headerRow.spacing = 12
    headerRow.translatesAutoresizingMaskIntoConstraints = false
    headerRow.addArrangedSubview(AppKitUI.makeLabel(metric.sectionTitle, font: .systemFont(ofSize: 13, weight: .semibold)))
    headerRow.addArrangedSubview(AppKitUI.makeSpacer())

    let ranges = StatisticsGraphRange.allCases
    let selectedIndex = ranges.firstIndex(of: selectedDetailRange) ?? 0
    let popup = ClosurePopUpButton(titles: ranges.map(\.title), selectedIndex: selectedIndex) { index in
      guard ranges.indices.contains(index) else { return }
      onSelectDetailRange(ranges[index])
    }
    popup.controlSize = .small
    headerRow.addArrangedSubview(popup)

    let panel = StatisticsMetricDetailPanelView(
      metric: metric,
      dashboardData: dashboardData,
      selectedRange: selectedDetailRange,
      accentColor: accentColor,
      localizer: localizer
    )
    let bounds = statisticsGraphBounds(for: selectedDetailRange, dashboardData: dashboardData)
    let footer = "\(StatisticsFormatting.formatDate(bounds.startDate)) to \(StatisticsFormatting.formatDate(bounds.endDate))"

    return GroupedFormSectionView(headerView: headerRow, footerText: footer, rows: [panel])
  }

  private func makeHistoryInsightsSection(
    viewModel: StatisticsViewModel,
    dashboardPresentation: StatisticsDashboardPresentation,
    localizer: AppLocalizer,
    accentColor: NSColor,
    onUpgrade: @escaping () -> Void,
    onToggleDebugPreview: @escaping () -> Void
  ) -> NSView {
    let stack = NSStackView()
    stack.orientation = .vertical
    stack.alignment = .leading
    stack.spacing = 14
    stack.translatesAutoresizingMaskIntoConstraints = false

    let topRow = NSStackView()
    topRow.orientation = .horizontal
    topRow.alignment = .top
    topRow.spacing = 12
    topRow.translatesAutoresizingMaskIntoConstraints = false

    let icon = AppKitUI.makeSymbolImageView("chart.line.uptrend.xyaxis", pointSize: 18, weight: .semibold, tintColor: accentColor)
    NSLayoutConstraint.activate([
      icon.widthAnchor.constraint(equalToConstant: 28),
      icon.heightAnchor.constraint(equalToConstant: 28),
    ])

    let textStack = NSStackView(views: [
      AppKitUI.makeLabel(localizer.string("History & Insights"), font: .systemFont(ofSize: 13, weight: .semibold)),
      AppKitUI.makeWrappingLabel(
        String(
          format: localizer.string("%@ captures are already tracked locally. Unlock long-term trends, storage growth, timing, milestones, and metric drilldowns."),
          dashboardPresentation.totalCaptureCount.formatted()
        ),
        font: .systemFont(ofSize: 11.5),
        color: .secondaryLabelColor
      ),
    ])
    textStack.orientation = .vertical
    textStack.alignment = .leading
    textStack.spacing = 4
    textStack.translatesAutoresizingMaskIntoConstraints = false

    topRow.addArrangedSubview(icon)
    topRow.addArrangedSubview(textStack)
    topRow.addArrangedSubview(AppKitUI.makeSpacer())

    let pills = [
      StatisticsInsightPillView(title: localizer.string("Tracked"), value: dashboardPresentation.totalCaptureCount.formatted()),
      StatisticsInsightPillView(title: localizer.string("Active Days"), value: viewModel.dashboardData.summary.activeCaptureDays.formatted()),
      StatisticsInsightPillView(title: localizer.string("Storage"), value: StatisticsFormatting.formatBytes(viewModel.dashboardData.summary.totalCaptureBytesProduced)),
    ]
    let pillsRow = NSStackView(views: pills)
    pillsRow.orientation = .horizontal
    pillsRow.alignment = .top
    pillsRow.distribution = .fillEqually
    pillsRow.spacing = 10
    pillsRow.translatesAutoresizingMaskIntoConstraints = false
    NSLayoutConstraint.activate(
      pills.dropFirst().map { $0.heightAnchor.constraint(equalTo: pills[0].heightAnchor) }
    )

    let buttonsRow = NSStackView()
    buttonsRow.orientation = .horizontal
    buttonsRow.alignment = .centerY
    buttonsRow.spacing = 10
    buttonsRow.translatesAutoresizingMaskIntoConstraints = false

    let unlockButton = ClosureButton(title: localizer.string("Unlock Full Statistics"), onAction: onUpgrade)
    unlockButton.bezelColor = .controlAccentColor
    buttonsRow.addArrangedSubview(unlockButton)

    #if DEBUG
    let debugButton = ClosureButton(
      title: localizer.string(viewModel.debugPreviewEnabled ? "Hide Debug Preview" : "Show Debug Preview"),
      onAction: onToggleDebugPreview
    )
    buttonsRow.addArrangedSubview(debugButton)
    #endif
    buttonsRow.addArrangedSubview(AppKitUI.makeSpacer())

    stack.addArrangedSubview(topRow)
    topRow.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
    stack.addArrangedSubview(pillsRow)
    pillsRow.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
    stack.addArrangedSubview(buttonsRow)
    buttonsRow.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true

    return GroupedFormSectionView(
      headerTitle: localizer.string("History & Insights"),
      footerText: localizer.string("Included with Lifetime and Supporter. No subscription."),
      rows: [stack]
    )
  }

  private func makeMilestonesSection(
    viewModel: StatisticsViewModel,
    dashboardPresentation: StatisticsDashboardPresentation,
    localizer: AppLocalizer
  ) -> NSView {
    GroupedFormSectionView(
      headerTitle: localizer.string("Milestones"),
      rows: [
        AppKitUI.makeLabeledRow(
          title: localizer.string("First Screenshot"),
          control: AppKitUI.makeLabel(
            StatisticsFormatting.formatDateOptional(viewModel.dashboardData.firstScreenshotAt),
            color: .secondaryLabelColor
          )
        ),
        AppKitUI.makeLabeledRow(
          title: localizer.string("First Recording"),
          control: AppKitUI.makeLabel(
            StatisticsFormatting.formatDateOptional(viewModel.dashboardData.firstRecordingAt),
            color: .secondaryLabelColor
          )
        ),
        AppKitUI.makeLabeledRow(
          title: localizer.string("Most Active Day"),
          control: AppKitUI.makeLabel(
            dashboardPresentation.mostActiveDayLabel,
            color: .secondaryLabelColor
          )
        ),
      ]
    )
  }
}
