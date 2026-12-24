import SwiftUI

struct SettingsStorageTabView: View {
  @ObservedObject var viewModel: StorageSettingsViewModel
  @AppStorage("studioBatchQueueURL") private var studioQueueURL = ""
  @State private var studioQueueToken = ""
  @State private var studioQueueTokenSaveFailed = false
  @AppStorage("studioBatchWindowStart") private var batchWindowStart = "07:00"
  @AppStorage("studioBatchWindowEnd") private var batchWindowEnd = "01:00"
  @AppStorage("studioBatchDurationMinutes") private var batchDurationMinutes = 15
  @State private var isLoadDecisionLogExpanded = true

  var body: some View {
    VStack(alignment: .leading, spacing: SettingsStyle.sectionSpacing) {
      recordingStatusSection
      recordingQualitySection
      studioBatchQueueSection
      diskUsageSection
    }
    .alert(isPresented: $viewModel.showLimitConfirmation) {
      guard let pending = viewModel.pendingLimit,
        StorageSettingsViewModel.storageOptions.indices.contains(pending.index)
      else {
        return Alert(title: Text("Adjust storage limit"), dismissButton: .default(Text("OK")))
      }

      let option = StorageSettingsViewModel.storageOptions[pending.index]
      let categoryName = pending.category.displayName
      return Alert(
        title: Text("Lower \(categoryName) limit?"),
        message: Text(
          "Reducing the \(categoryName) limit to \(option.label) will immediately delete the oldest \(categoryName) data to stay under the new cap."
        ),
        primaryButton: .destructive(Text("Confirm")) {
          viewModel.applyLimit(for: pending.category, index: pending.index)
        },
        secondaryButton: .cancel {
          viewModel.pendingLimit = nil
          viewModel.showLimitConfirmation = false
        }
      )
    }
  }

  private var studioBatchQueueSection: some View {
    SettingsSection(
      title: String(localized: "Studio batch processing"),
      subtitle: String(localized: "Send completed screenshot batches to your always-on Mac Studio for scheduled analysis.")
    ) {
      VStack(alignment: .leading, spacing: 14) {
        VStack(alignment: .leading, spacing: 6) {
          Text(String(localized: "Studio queue URL"))
            .font(.custom("Figtree", size: 13)).fontWeight(.semibold)
          TextField("http://mac-studio:18765", text: $studioQueueURL)
            .textFieldStyle(.roundedBorder)
        }
        VStack(alignment: .leading, spacing: 6) {
          Text(String(localized: "Shared token"))
            .font(.custom("Figtree", size: 13)).fontWeight(.semibold)
          SecureField(String(localized: "Required; use the same secret configured on the Studio"), text: $studioQueueToken)
            .textFieldStyle(.roundedBorder)
            .onAppear { studioQueueToken = KeychainBackedSetting.studioQueueToken.load() ?? "" }
            .onChange(of: studioQueueToken) {
              // Loading the saved token also lands here; don't write it back.
              guard studioQueueToken != (KeychainBackedSetting.studioQueueToken.load() ?? "")
              else { return }
              studioQueueTokenSaveFailed =
                !KeychainBackedSetting.studioQueueToken.save(studioQueueToken)
            }
          if studioQueueTokenSaveFailed {
            SettingsMetadata(
              text: String(
                localized:
                  "Couldn't save your API key to Keychain. Please unlock Keychain and try again.")
            )
          }
        }
        HStack(spacing: 16) {
          scheduleField(String(localized: "Start"), value: $batchWindowStart)
          scheduleField(String(localized: "Stop"), value: $batchWindowEnd)
          SettingsMetadata(text: String(localized: "Helsinki time"))
        }
        HStack {
          Text(String(localized: "Batch duration"))
            .font(.custom("Figtree", size: 13)).fontWeight(.semibold)
          Spacer()
          settingsMenu(
            selected: String(localized: "\(batchDurationMinutes) minutes"),
            options: [5, 10, 15, 30, 45, 60].map { ($0, String(localized: "\($0) minutes")) },
            onSelect: { batchDurationMinutes = $0 }
          )
        }
        SettingsMetadata(
          text: String(localized: "Leave the URL empty to analyze on this Mac. When set, batches upload to the Studio and completed cards import when Dayflow is awake.")
        )

        HStack(spacing: 12) {
          SettingsPrimaryButton(
            title: viewModel.isForceSendingStudioQueue
              ? String(localized: "Sending…") : String(localized: "Force send queue now"),
            systemImage: "paperplane.fill",
            isLoading: viewModel.isForceSendingStudioQueue,
            isDisabled: studioQueueURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
            action: viewModel.forceSendStudioQueue
          )

          SettingsSecondaryButton(
            title: String(localized: "Refresh diagnostics"),
            systemImage: "arrow.clockwise",
            action: viewModel.refreshStudioLoadDecisions
          )
        }

        if let message = viewModel.studioQueueSendMessage {
          Text(message)
            .font(.custom("Figtree", size: 12))
            .foregroundColor(SettingsStyle.secondary)
        }

        Text(String(localized: "Automatic uploads wait only when system load is high or thermal pressure is serious. The Studio controls when analysis runs. Send now overrides the load check; network access rules and host availability still apply."))
          .font(.custom("Figtree", size: 12))
          .foregroundColor(SettingsStyle.secondary)

        DisclosureGroup(isExpanded: $isLoadDecisionLogExpanded) {
          if viewModel.studioLoadDecisions.isEmpty {
            Text(String(localized: "No load checks recorded yet."))
              .font(.custom("Figtree", size: 12))
              .foregroundColor(SettingsStyle.secondary)
              .padding(.top, 8)
          } else {
            VStack(alignment: .leading, spacing: 7) {
              ForEach(Array(viewModel.studioLoadDecisions.prefix(8))) { decision in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                  Text(decision.checkedAt.formatted(date: .abbreviated, time: .shortened))
                    .frame(width: 125, alignment: .leading)
                    .foregroundColor(SettingsStyle.meta)
                  Text(decision.explanation)
                    .foregroundColor(decision.deferredForLoad ? SettingsStyle.ink : SettingsStyle.secondary)
                }
                .font(.custom("Figtree", size: 11))
              }
            }
            .padding(.top, 8)
          }
        } label: {
          Text(String(localized: "Recent system load at upload checks"))
            .font(.custom("Figtree", size: 13))
            .fontWeight(.semibold)
            .foregroundColor(SettingsStyle.text)
        }

        DisclosureGroup {
          if viewModel.studioUploadEvents.isEmpty {
            Text(String(localized: "No upload attempts recorded yet."))
              .font(.custom("Figtree", size: 12))
              .foregroundColor(SettingsStyle.secondary)
              .padding(.top, 8)
          } else {
            VStack(alignment: .leading, spacing: 7) {
              ForEach(viewModel.studioUploadEvents) { event in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                  Text(event.timestamp.formatted(date: .abbreviated, time: .shortened))
                    .frame(width: 125, alignment: .leading)
                    .foregroundColor(SettingsStyle.meta)
                  Text("Batch \(event.batchId): \(event.message)")
                    .foregroundColor(event.succeeded ? SettingsStyle.secondary : SettingsStyle.ink)
                }
                .font(.custom("Figtree", size: 11))
              }
            }
            .padding(.top, 8)
          }
        } label: {
          Text(String(localized: "Recent upload attempts"))
            .font(.custom("Figtree", size: 13))
            .fontWeight(.semibold)
            .foregroundColor(SettingsStyle.text)
        }
      }
    }
  }

  private func scheduleField(_ title: String, value: Binding<String>) -> some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(title).font(.custom("Figtree", size: 13)).fontWeight(.semibold)
      TextField("HH:mm", text: value)
        .textFieldStyle(.roundedBorder)
        .frame(width: 78)
    }
  }

  // MARK: - Recording Status

  private var recordingStatusSection: some View {
    let permissionGranted = viewModel.storagePermissionGranted == true
    let recordingEnabled = AppState.shared.isRecording
    let isRecording = permissionGranted && recordingEnabled
    let recorderStatus: SettingsStatusDot.State =
      isRecording ? .good : (permissionGranted ? .idle : .bad)
    let recorderLabel =
      isRecording
      ? String(localized: "Active")
      : (permissionGranted
        ? String(localized: "Idle")
        : String(
          localized: "Permission required",
          comment: "Screen recording is blocked because permission has not been granted."))

    return SettingsSection(
      title: String(localized: "Recording status"),
      subtitle: String(localized: "Ensure Dayflow can capture your screen.")
    ) {
      VStack(alignment: .leading, spacing: 0) {
        SettingsRow(label: String(localized: "Screen recording permission")) {
          SettingsStatusDot(
            state: permissionGranted ? .good : .bad,
            label: permissionGranted ? String(localized: "Granted") : String(localized: "Missing")
          )
        }

        SettingsRow(label: String(localized: "Recorder"), showsDivider: false) {
          SettingsStatusDot(
            state: recorderStatus,
            label: recorderLabel
          )
        }

        HStack(spacing: 14) {
          SettingsPrimaryButton(
            title: viewModel.isRefreshingStorage
              ? String(localized: "Checking…") : String(localized: "Run status check"),
            isLoading: viewModel.isRefreshingStorage,
            action: viewModel.runStorageStatusCheck
          )

          if let last = viewModel.lastStorageCheck {
            SettingsMetadata(text: String(localized: "Last checked \(relativeDate(last))"))
          }
        }
        .padding(.top, 18)
      }
    }
  }

  // MARK: - Recording quality

  private var recordingQualitySection: some View {
    SettingsSection(
      title: String(localized: "Recording quality"),
      subtitle: String(localized: "Higher resolution and more frequent captures use more disk.")
    ) {
      VStack(alignment: .leading, spacing: 0) {
        SettingsRow(
          label: String(localized: "Resolution"),
          subtitle: String(localized: "Height each frame is scaled to")
        ) {
          settingsMenu(
            selected: ScreenshotConfig.label(forHeight: viewModel.captureHeight),
            options: ScreenshotConfig.heightOptions.map {
              ($0, ScreenshotConfig.label(forHeight: $0))
            },
            onSelect: viewModel.setCaptureHeight
          )
        }

        SettingsRow(
          label: String(localized: "Capture frequency"),
          subtitle: String(localized: "How often a frame is taken"), showsDivider: false
        ) {
          settingsMenu(
            selected: ScreenshotConfig.label(forInterval: viewModel.captureInterval),
            options: ScreenshotConfig.intervalOptions.map {
              ($0, ScreenshotConfig.label(forInterval: $0))
            },
            onSelect: viewModel.setCaptureInterval
          )
        }

        VStack(alignment: .leading, spacing: 4) {
          SettingsMetadata(text: viewModel.recordingEstimateText())
          if let observed = viewModel.observedRateText() {
            SettingsMetadata(text: observed)
          }
        }
        .padding(.top, 18)
      }
    }
  }

  /// Compact dropdown matching the storage-limit picker below.
  private func settingsMenu<Value: Hashable>(
    selected: String,
    options: [(value: Value, label: String)],
    onSelect: @escaping (Value) -> Void
  ) -> some View {
    Menu {
      ForEach(options, id: \.value) { option in
        Button(option.label) { onSelect(option.value) }
      }
    } label: {
      HStack(spacing: 5) {
        Text(selected)
          .font(.custom("Figtree", size: 13))
          .fontWeight(.semibold)
        Image(systemName: "chevron.down")
          .font(.system(size: 10, weight: .semibold))
      }
      .foregroundColor(SettingsStyle.ink)
      .padding(.horizontal, 12)
      .padding(.vertical, 7)
      .background(
        RoundedRectangle(cornerRadius: 7, style: .continuous)
          .fill(Color.black.opacity(0.05))
      )
    }
    .menuStyle(BorderlessButtonMenuStyle())
    .menuIndicator(.hidden)
    .fixedSize()
    .pointingHandCursor()
  }

  // MARK: - Disk usage

  private var diskUsageSection: some View {
    SettingsSection(
      title: String(localized: "Disk usage"),
      subtitle: String(localized: "Open folders or adjust per-type storage caps.")
    ) {
      VStack(alignment: .leading, spacing: 0) {
        usageRow(
          category: .recordings,
          label: String(localized: "Recordings"),
          size: viewModel.recordingsUsageBytes,
          limitIndex: viewModel.recordingsLimitIndex,
          limitBytes: viewModel.recordingsLimitBytes,
          action: viewModel.openRecordingsFolder
        )
        usageRow(
          category: .timelapses,
          label: String(localized: "Timelapses"),
          size: viewModel.timelapseUsageBytes,
          limitIndex: viewModel.timelapsesLimitIndex,
          limitBytes: viewModel.timelapsesLimitBytes,
          action: viewModel.openTimelapseFolder,
          showsDivider: false
        )

        Text(viewModel.storageFooterText())
          .font(.custom("Figtree", size: 12))
          .foregroundColor(SettingsStyle.meta)
          .fixedSize(horizontal: false, vertical: true)
          .padding(.top, 18)
      }
    }
  }

  /// One category of storage: label + usage metadata on the left, Open +
  /// limit controls on the right, progress bar spanning full width below.
  /// Uses the single ink accent — categories differ by label, not color.
  private func usageRow(
    category: StorageCategory,
    label: String,
    size: Int64,
    limitIndex: Int,
    limitBytes: Int64,
    action: @escaping () -> Void,
    showsDivider: Bool = true
  ) -> some View {
    let usageString = viewModel.usageFormatter.string(fromByteCount: size)
    let progress: Double? =
      limitBytes == Int64.max || limitBytes == 0
      ? nil : min(Double(size) / Double(limitBytes), 1.0)
    let percentString: String? = progress.map { String(format: "%.0f%%", $0 * 100) }
    let metadata = [usageString, percentString].compactMap { $0 }.joined(separator: " · ")
    let option = StorageSettingsViewModel.storageOptions[limitIndex]

    return VStack(alignment: .leading, spacing: 0) {
      HStack(alignment: .center, spacing: 16) {
        VStack(alignment: .leading, spacing: 3) {
          Text(label)
            .font(.custom("Figtree", size: 14))
            .fontWeight(.semibold)
            .foregroundColor(SettingsStyle.text)
          Text(metadata)
            .font(.custom("Figtree", size: 12))
            .foregroundColor(SettingsStyle.secondary)
        }
        Spacer(minLength: 12)

        HStack(spacing: 8) {
          SettingsSecondaryButton(title: String(localized: "Open"), action: action)

          Menu {
            ForEach(StorageSettingsViewModel.storageOptions) { candidate in
              Button(candidate.label) {
                viewModel.handleLimitSelection(for: category, index: candidate.id)
              }
            }
          } label: {
            HStack(spacing: 5) {
              Text(option.label)
                .font(.custom("Figtree", size: 13))
                .fontWeight(.semibold)
              Image(systemName: "chevron.down")
                .font(.system(size: 10, weight: .semibold))
            }
            .foregroundColor(SettingsStyle.ink)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(
              RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(Color.black.opacity(0.05))
            )
          }
          .menuStyle(BorderlessButtonMenuStyle())
          .menuIndicator(.hidden)
          .fixedSize()
          .pointingHandCursor()
        }
      }
      .padding(.vertical, SettingsStyle.rowVerticalPadding)

      if let progress {
        ProgressView(value: progress)
          .progressViewStyle(LinearProgressViewStyle(tint: SettingsStyle.ink))
          .padding(.bottom, 14)
      }

      if showsDivider {
        Rectangle()
          .fill(SettingsStyle.divider)
          .frame(height: 1)
      }
    }
  }

  private func relativeDate(_ date: Date) -> String {
    let formatter = RelativeDateTimeFormatter()
    formatter.unitsStyle = .abbreviated
    return formatter.localizedString(for: date, relativeTo: Date())
  }
}
