import SwiftUI
import UIKit
import WisperCore

/// What is needed now and then, off the home page: a field to try the keyboard in, how the session
/// works, and the diagnostics.
struct HelpView: View {
    @EnvironmentObject private var engine: DictationEngine
    @State private var scratch = ""
    @State private var recordsKeyStrokes = SharedStore.appGroup.recordsKeyStrokes
    @State private var keyStrokes = SharedStore.appGroup.keyStrokeCount
    @State private var diagnostics = SharedStore.appGroup.diagnosticsText
    @Environment(\.scenePhase) private var scenePhase
    // Read so that the page is laid out again, with fonts of the new size, when the user changes the text size.
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                section("Try the keyboard") {
                    TextField("Or test the keyboard here", text: $scratch, axis: .vertical)
                        .font(Theme.font(17))
                        .foregroundStyle(Theme.text)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                        .frame(minHeight: 48)
                        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.hairline, lineWidth: 1))
                        .accessibilityIdentifier("scratch-field")
                    #if DEBUG
                    if QuietField.isWanted { QuietField().frame(height: 44) }
                    #endif
                    if !engine.lastDiagnostics.isEmpty {
                        note("Last dictation: \(engine.lastDiagnostics)")
                    }
                }

                section("Dictation") {
                    if case .downloading = engine.modelState {
                        note("Getting the speech model the first time takes a minute or two. Keep BetterWisper open until this page says it is ready; the keyboard can dictate from then on.")
                            .accessibilityIdentifier("model-loading-note")
                    }
                    note("The keyboard records and turns your speech into text by itself, in whatever app you are typing. BetterWisper does not have to be open. It needs Full Access for the keyboard, and the microphone allowed for BetterWisper.")
                        .accessibilityIdentifier("how-it-works-note")
                    if case .failed(let problem) = engine.modelState {
                        note("The speech model could not be loaded: \(problem)")
                        Button("Try again") { Task { await engine.loadModel() } }
                            .accessibilityIdentifier("model-retry")
                    }
                }

                section("Diagnostics") {
                    ShareLink(item: diagnostics) {
                        ThemeRow(title: "Share diagnostics log", value: nil, symbol: "square.and.arrow.up")
                    }
                    .buttonStyle(DimWhenPressed())
                    .accessibilityIdentifier("share-diagnostics")
                    ThemeRule()
                    note("If dictation misbehaves, send this log. It lists what the app and the keyboard did, with no audio and no transcribed text. While typing is recorded (the switch below), it also has the keys you typed.")
                        .padding(.top, 10)
                }

                section("Typing") {
                    Toggle(isOn: $recordsKeyStrokes) {
                        Text("Record typing diagnostics")
                            .font(Theme.font(17, .medium))
                            .foregroundStyle(Theme.text)
                    }
                    .tint(Theme.accent)
                    .frame(minHeight: 54)
                    .accessibilityIdentifier("record-typing")
                    .onChange(of: recordsKeyStrokes) {
                        SharedStore.appGroup.recordsKeyStrokes = recordsKeyStrokes
                        readDiagnostics()
                    }
                    ThemeRule()
                    // Always there: a page that changes length under the finger jumps, and takes the switch off the screen.
                    Button {
                        SharedStore.appGroup.clearKeyStrokes()
                        readDiagnostics()
                    } label: {
                        Text("Clear \(keyStrokes) recorded keys")
                            .font(Theme.font(17, .medium))
                            .foregroundStyle(keyStrokes == 0 ? Theme.secondary : Theme.problem)
                            .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(DimWhenPressed())
                    .disabled(keyStrokes == 0)
                    .accessibilityIdentifier("clear-typing")
                    ThemeRule()
                    note("Helps find out why wrong letters come out. While this is on, the BetterWisper keyboard records which keys you type in any app, where your finger was and when, so what you wrote can be read from it. Fields that say they are for a password, a code, a card or numbers only are left out. The last \(SharedStore.mostKeyStrokes) keys stay on this iPhone. Nobody gets them unless you share the diagnostics log. Turning this off deletes them.")
                        .padding(.top, 10)
                }
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 28)
            // On the unfolded iPhone Duo the lines would be too long to read.
            .frame(maxWidth: 620, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(Theme.ground.ignoresSafeArea())
        .scrollDismissesKeyboard(.interactively)
        .toolbar(.visible, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) { ThemeLabel("Help", color: Theme.text).accessibilityAddTraits(.isHeader).accessibilityIdentifier("help-title") }
        }
        .toolbarBackground(Theme.ground, for: .navigationBar)
        .onAppear { readDiagnostics() }
        // The keyboard writes while another app is in front, or this page's own field has the cursor.
        .onChange(of: scenePhase) { readDiagnostics() }
        .onChange(of: scratch) { Task { try? await Task.sleep(for: .seconds(1.5)); readDiagnostics() } }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ThemeLabel(title).padding(.top, 28).padding(.bottom, 2)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(Theme.font(14, relativeTo: .footnote))
            .foregroundStyle(Theme.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func readDiagnostics() {
        let store = SharedStore.appGroup
        keyStrokes = store.keyStrokeCount
        diagnostics = store.diagnosticsText
    }
}
