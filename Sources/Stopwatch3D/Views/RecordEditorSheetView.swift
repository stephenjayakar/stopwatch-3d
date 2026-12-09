import Stopwatch3DCore
import SwiftUI

struct RecordEditorSheetView: View {
    let model: AppModel
    var isSnapshotRendering: Bool = false
    let onClose: () -> Void

    @State private var editingOriginalKey: LocalDayKey?
    @State private var formDate: Date = Date()
    @State private var durationText: String = ""
    @State private var noteText: String = ""
    @State private var isFormOpen: Bool = false

    private var stats: RecordSummaryStats {
        model.summaryStats
    }

    private var records: [DailyRecord] {
        model.sortedRecords
    }

    private var parsedFormDuration: TimeInterval? {
        TimeParser.parse(durationText)
    }

    private var formTargetKey: LocalDayKey {
        LocalDayKey(date: formDate)
    }

    private var existingCollision: DailyRecord? {
        guard let existing = model.store.record(for: formTargetKey) else { return nil }
        if editingOriginalKey == formTargetKey { return nil }
        return existing
    }

    var body: some View {
        OceanModalCard(width: 640) {
            VStack(spacing: 14) {
                headerRow
                statsStrip
                chartCard

                if isFormOpen {
                    editorFormCard
                }

                recordsListSection
            }
            .padding(20)
            .frame(height: 448)
        }
    }

    private var headerRow: some View {
        HStack {
            HStack(spacing: 9) {
                Image(systemName: "chart.bar.doc.horizontal")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Color(red: 0.42, green: 0.94, blue: 0.96))
                Text("Daily Records")
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
            }

            Spacer()

            Button {
                openAddForm(for: model.todayKey)
            } label: {
                Label("Add Day", systemImage: "plus")
                    .font(.system(size: 12.5, weight: .bold, design: .rounded))
                    .foregroundStyle(Color(red: 0.02, green: 0.14, blue: 0.24))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Color(red: 0.38, green: 0.94, blue: 0.96), in: Capsule())
            }
            .buttonStyle(.plain)

            Button("Done", action: onClose)
                .buttonStyle(OceanSecondaryButtonStyle())
        }
    }

    private var statsStrip: some View {
        HStack(spacing: 10) {
            statTile(title: "DAYS LOGGED", value: "\(stats.totalDays)", accent: .white)
            statTile(
                title: "ALL-TIME BEST",
                value: stats.bestRecord.map { TimeFormatting.formatHMS($0.duration) } ?? "00:00:00",
                accent: Color(red: 1.0, green: 0.86, blue: 0.40)
            )
            statTile(
                title: "7-DAY AVG",
                value: TimeFormatting.formatHMS(stats.sevenDayAverage),
                accent: Color(red: 0.42, green: 0.94, blue: 0.96)
            )
            statTile(
                title: "STREAK",
                value: "\(stats.currentStreak)d",
                accent: Color(red: 0.46, green: 0.96, blue: 0.72)
            )
        }
    }

    private func statTile(title: String, value: String, accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 9.5, weight: .bold, design: .rounded))
                .tracking(0.8)
                .foregroundStyle(.white.opacity(0.55))
            Text(value)
                .font(.system(size: 15, weight: .bold, design: .monospaced))
                .foregroundStyle(accent)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(Color.black.opacity(0.24))
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.10), lineWidth: 1)
                )
        )
    }

    private var chartCard: some View {
        let points = stats.last14Days
        let maxDuration = max(points.map(\.duration).max() ?? 0, 1)

        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("LAST 14 DAYS")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .tracking(0.9)
                    .foregroundStyle(.white.opacity(0.58))
                Spacer()
                Text("Click any bar to edit")
                    .font(.system(size: 10.5, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.45))
            }

            HStack(alignment: .bottom, spacing: 6) {
                ForEach(points) { point in
                    let ratio = point.duration > 0 ? max(0.10, point.duration / maxDuration) : 0.04
                    let isToday = point.dayKey == model.todayKey
                    let isBest = stats.bestRecord?.dateKey == point.dayKey && point.duration > 0

                    Button {
                        if let existing = model.store.record(for: point.dayKey) {
                            openEditForm(for: existing)
                        } else {
                            openAddForm(for: point.dayKey)
                        }
                    } label: {
                        VStack(spacing: 4) {
                            RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                                .fill(
                                    point.duration > 0
                                        ? (isBest
                                            ? Color(red: 1.0, green: 0.85, blue: 0.38)
                                            : (isToday
                                                ? Color(red: 0.42, green: 0.95, blue: 0.96)
                                                : Color(red: 0.24, green: 0.72, blue: 0.96)))
                                        : Color.white.opacity(0.12)
                                )
                                .frame(height: max(3, CGFloat(ratio) * 52))
                                .frame(maxWidth: .infinity)

                            Text(point.shortLabel)
                                .font(.system(size: 8.5, weight: isToday ? .bold : .medium, design: .rounded))
                                .foregroundStyle(isToday ? .white.opacity(0.92) : .white.opacity(0.48))
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, maxHeight: 72, alignment: .bottom)
                    }
                    .buttonStyle(.plain)
                    .help("\(point.dayKey.rawValue): \(TimeFormatting.formatHMS(point.duration))")
                }
            }
            .frame(height: 74)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.black.opacity(0.24))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.10), lineWidth: 1)
                )
        )
    }

    private var editorFormCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(editingOriginalKey == nil ? "Add Daily Record" : "Edit \(editingOriginalKey!.rawValue)")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                Spacer()
                if let collision = existingCollision {
                    Text("Overwrites existing \(TimeFormatting.formatHMS(collision.duration))")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color(red: 1.0, green: 0.82, blue: 0.42))
                }
            }

            HStack(spacing: 10) {
                DatePicker("", selection: $formDate, displayedComponents: .date)
                    .labelsHidden()
                    .datePickerStyle(.compact)

                TextField("Duration (e.g. 01:25:00 or 45m)", text: $durationText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color.black.opacity(0.30))
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .strokeBorder(
                                        parsedFormDuration != nil
                                            ? Color(red: 0.35, green: 0.90, blue: 0.98).opacity(0.45)
                                            : Color(red: 1.0, green: 0.45, blue: 0.45).opacity(0.65),
                                        lineWidth: 1
                                    )
                            )
                    )

                if let parsed = parsedFormDuration {
                    Text(TimeFormatting.formatHMS(parsed))
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Color(red: 0.46, green: 0.96, blue: 0.82))
                }
            }

            HStack(spacing: 10) {
                TextField("Optional note...", text: $noteText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12.5, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color.black.opacity(0.28))
                    )

                Button("Cancel") {
                    isFormOpen = false
                }
                .buttonStyle(OceanSecondaryButtonStyle())

                Button("Save") {
                    if let parsed = parsedFormDuration {
                        model.saveRecord(
                            originalKey: editingOriginalKey,
                            newKey: formTargetKey,
                            duration: parsed,
                            note: noteText.trimmingCharacters(in: .whitespacesAndNewlines)
                        )
                        isFormOpen = false
                    }
                }
                .disabled(parsedFormDuration == nil)
                .buttonStyle(OceanPrimaryButtonStyle())
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(red: 0.08, green: 0.24, blue: 0.42).opacity(0.60))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color(red: 0.40, green: 0.92, blue: 0.96).opacity(0.35), lineWidth: 1)
                )
        )
    }

    private var recordsListSection: some View {
        Group {
            if records.isEmpty {
                VStack(spacing: 8) {
                    Spacer()
                    Image(systemName: "water.waves")
                        .font(.system(size: 26))
                        .foregroundStyle(.white.opacity(0.45))
                    Text("No daily records saved yet")
                        .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.75))
                    Text("Run the timer and press R to record your max for the day, or click Add Day.")
                        .font(.system(size: 12, design: .rounded))
                        .foregroundStyle(.white.opacity(0.50))
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if isSnapshotRendering {
                VStack(spacing: 7) {
                    ForEach(records.prefix(3)) { record in
                        recordRow(record)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            } else {
                ScrollView {
                    VStack(spacing: 7) {
                        ForEach(records) { record in
                            recordRow(record)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
    }

    private func recordRow(_ record: DailyRecord) -> some View {
        let cycles = PomodoroState(totalElapsed: record.duration).completedCycles
        let isBest = stats.bestRecord?.dateKey == record.dateKey && record.duration > 0

        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(record.dateKey.displayTitle(relativeTo: model.todayKey))
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                    if isBest {
                        Image(systemName: "crown.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(Color(red: 1.0, green: 0.85, blue: 0.36))
                    }
                }
                if !record.note.isEmpty {
                    Text(record.note)
                        .font(.system(size: 11.5, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.62))
                        .lineLimit(1)
                }
            }

            Spacer()

            if cycles > 0 {
                HStack(spacing: 3) {
                    Image(systemName: "sun.max.fill")
                        .font(.system(size: 10))
                    Text("\(cycles)")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                }
                .foregroundStyle(Color(red: 1.0, green: 0.85, blue: 0.38))
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(Color(red: 1.0, green: 0.85, blue: 0.38).opacity(0.14), in: Capsule())
            }

            Text(TimeFormatting.formatHMS(record.duration))
                .font(.system(size: 14, weight: .bold, design: .monospaced))
                .foregroundStyle(Color(red: 0.56, green: 0.95, blue: 0.98))

            HStack(spacing: 4) {
                Button {
                    openEditForm(for: record)
                } label: {
                    Image(systemName: "pencil")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.78))
                        .frame(width: 26, height: 24)
                        .background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 6))
                }
                .buttonStyle(.plain)

                Button {
                    model.deleteRecord(for: record.dateKey)
                    if editingOriginalKey == record.dateKey {
                        isFormOpen = false
                    }
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color(red: 1.0, green: 0.58, blue: 0.55))
                        .frame(width: 26, height: 24)
                        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 6))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.white.opacity(0.07))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
                )
        )
    }

    private func openAddForm(for dayKey: LocalDayKey) {
        editingOriginalKey = nil
        formDate = dayKey.date() ?? model.now
        durationText = "00:25:00"
        noteText = ""
        isFormOpen = true
    }

    private func openEditForm(for record: DailyRecord) {
        editingOriginalKey = record.dateKey
        formDate = record.dateKey.date() ?? model.now
        durationText = TimeFormatting.formatHMS(record.duration)
        noteText = record.note
        isFormOpen = true
    }
}
