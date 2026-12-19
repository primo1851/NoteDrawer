import SwiftUI

/// The feature walkthrough (KAN-7): one step at a time, with chapters to jump between,
/// picking up where it was left. Finishing the last step starts it afresh next time.
struct FeatureTourView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(FeatureTour.progressKey) private var progress = ""
    @State private var at = FeatureTour.Position(chapter: 0, step: 0)

    private var chapter: FeatureTour.Chapter { FeatureTour.chapters[FeatureTour.clamped(at).chapter] }
    private var step: FeatureTour.Step { FeatureTour.step(at: at) }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(spacing: 16) {
                        Text("\(FeatureTour.ordinal(at)) of \(FeatureTour.stepCount)")
                            .font(.caption).foregroundStyle(.secondary).monospacedDigit()
                        Image(systemName: step.symbol)
                            .font(.system(size: 54))
                            .foregroundStyle(ReleaseAppearance.accent)
                            .frame(minHeight: 64)
                            .accessibilityHidden(true)
                        Text(step.title)
                            .font(.system(.title2, design: .serif).weight(.semibold))
                            .multilineTextAlignment(.center)
                            .accessibilityAddTraits(.isHeader)
                        Text(step.text)
                            .font(.body).foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: 460)
                            .fixedSize(horizontal: false, vertical: true)
                        Label {
                            Text("Where: \(step.place)")
                        } icon: {
                            Image(systemName: "mappin.and.ellipse")
                        }
                        .font(.callout)
                        .padding(.horizontal, 14).padding(.vertical, 10)
                        .background(ReleaseAppearance.panel, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control))
                    }
                    .padding(24)
                    .frame(maxWidth: .infinity)
                    .id(step.id)
                    .transition(reduceMotion ? .opacity : .asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                                                     removal: .opacity))
                }
                Divider()
                HStack(spacing: 12) {
                    Button { move(FeatureTour.previous(at)) } label: {
                        Label("Back", systemImage: "chevron.left").frame(minWidth: 80, minHeight: 44)
                    }
                    .buttonStyle(.bordered)
                    .disabled(FeatureTour.previous(at) == nil)
                    Spacer()
                    if FeatureTour.next(at) != nil {
                        Button { move(FeatureTour.next(at)) } label: {
                            Text("Next").frame(minWidth: 80, minHeight: 44)
                        }
                        .buttonStyle(.borderedProminent)
                    } else {
                        Button { progress = ""; dismiss() } label: {
                            Text("Finish").frame(minWidth: 80, minHeight: 44)
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
                .padding(.horizontal, 24).padding(.vertical, 14)
            }
            .navigationTitle(chapter.title)
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        ForEach(Array(FeatureTour.chapters.enumerated()), id: \.element.id) { index, chapter in
                            Button {
                                move(FeatureTour.Position(chapter: index, step: 0))
                            } label: {
                                if index == FeatureTour.clamped(at).chapter {
                                    Label(chapter.title, systemImage: "checkmark")
                                } else {
                                    Text(chapter.title)
                                }
                            }
                        }
                    } label: {
                        Label("Chapters", systemImage: "list.bullet")
                    }
                    .accessibilityLabel("Chapters")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .onAppear { at = FeatureTour.position(from: progress.isEmpty ? nil : progress) }
    }

    private func move(_ to: FeatureTour.Position?) {
        guard let to else { return }
        withAnimation(.calm(.snappy, reduceMotion: reduceMotion)) { at = to }
        progress = FeatureTour.stored(to)
    }
}
