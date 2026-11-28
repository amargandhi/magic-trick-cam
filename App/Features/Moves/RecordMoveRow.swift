//  RecordMoveRow.swift
//  One row for the cue editor: "Record my move", with "Recorded" or "Not recorded", that opens the sheet.
//  Pass a remote to show that one move's state; leave it out to show both.

import SwiftUI

struct RecordMoveRow: View {
    @Environment(MoveRecorder.self) private var recorder
    var remote: MoveRemote? = nil
    @State private var showsSheet = false

    private var status: String {
        if let remote { return recorder.hasMove(remote) ? "Recorded" : "Not recorded" }
        return MoveRemote.allCases
            .map { "\($0.title): \(recorder.hasMove($0) ? "recorded" : "not recorded")" }
            .joined(separator: " · ")
    }

    private var title: String {
        switch remote {
        case .watch: "Record my wrist move"
        case .airPods: "Record my head move"
        case nil: "Record my move"
        }
    }

    var body: some View {
        Button {
            showsSheet = true
        } label: {
            HStack(spacing: Tokens.Space.sm) {
                Image(systemName: "record.circle")
                    .font(Tokens.Typo.headline)
                    .foregroundStyle(Tokens.accent.fill)
                    .frame(width: Tokens.Space.touch)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
                    Text(title)
                        .font(Tokens.Typo.body)
                        .foregroundStyle(Tokens.Palette.ink)
                    Text(status)
                        .font(Tokens.Typo.caption)
                        .foregroundStyle(Tokens.Palette.ink2)
                }
                Spacer(minLength: Tokens.Space.xs)
                Image(systemName: "chevron.right")
                    .font(Tokens.Typo.caption)
                    .foregroundStyle(Tokens.Palette.ink3)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: Tokens.Space.touch)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityValue(status)
        .accessibilityHint("Opens the recorder")
        .sheet(isPresented: $showsSheet) {
            RecordMoveSheet(remote: remote ?? .airPods)
        }
    }
}

#Preview {
    List {
        RecordMoveRow()
        RecordMoveRow(remote: .watch)
        RecordMoveRow(remote: .airPods)
    }
    .environment(MoveRecorder(watchLink: WatchLink(), headLink: HeadLink()))
}
