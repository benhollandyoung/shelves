import Combine
import SwiftUI
import WebKit

/// One video, or a shelf as a queue, in its own window. Watch time is logged in one-minute chunks,
/// so the weekly review stays current even if the app quits mid-video.
/// For a single video, a transcript can open on the left and notes on the right. Both are optional.
struct PlayerWindow: View {
    let session: PlaySession

    @Environment(AppModel.self) private var model
    @State private var started = Date()
    @State private var flushedSeconds = 0
    @State private var ticker = Timer.publish(every: 60, on: .main, in: .common).autoconnect()
    @State private var showTranscript = false
    @State private var showNotes = false
    @State private var bridge = PlayerBridge()
    /// Speed chosen in this window. It is not saved anywhere.
    @State private var rate: Double = 1
    /// Last playback time the embed reported, used by the transcript and the arrow-key seeks.
    @State private var currentTime: Double = 0
    /// Autoplay starts the video, so assume playing until the embed says otherwise.
    @State private var isPlaying = true

    /// Transcript and notes attach to one video, so they only exist for single-video windows.
    private var single: Video? { session.videos.count == 1 ? session.videos.first : nil }

    /// Chapters come from the single video's transcript. Empty when there are none.
    private var chapters: [Chapter] {
        guard let single else { return [] }
        return transcriptChapters(in: model.annotations.transcript(for: single.id))
    }

    /// Where the first video was last left. Nil means it starts from the beginning.
    private var resumeStart: Int? {
        guard let first = session.videos.first else { return nil }
        return resumePoint(saved: model.playback.position(for: first.id), duration: first.durationSeconds)
    }

    /// Total runtime of the queue. Zero means unknown (for example, a resumed video), so no cap applies.
    private var runtime: Int { session.videos.reduce(0) { $0 + $1.durationSeconds } }

    var body: some View {
        HStack(spacing: 0) {
            if showTranscript, let video = single {
                TranscriptPane(video: video, currentTime: currentTime, onSeek: jump(to:))
                    .frame(width: 300)
                Divider()
            }
            EmbeddedPlayer(
                videoIDs: session.videos.map(\.id),
                bridge: bridge,
                startSeconds: resumeStart,
                onStatus: { time, state in
                    currentTime = time
                    if let state, let playing = isPlayingState(state) { isPlaying = playing }
                    guard let first = session.videos.first else { return }
                    model.playback.record(videoID: first.id, seconds: time, duration: first.durationSeconds)
                }
            )
                .frame(minWidth: 480, minHeight: 270)
        }
        .focusable()
        .focusEffectDisabled()
        .onKeyPress(.space) {
            if isPlaying { bridge.pause() } else { bridge.play() }
            isPlaying.toggle()
            return .handled
        }
        .onKeyPress(.leftArrow) {
            jump(to: skippedTime(from: currentTime, by: -5))
            return .handled
        }
        .onKeyPress(.rightArrow) {
            jump(to: skippedTime(from: currentTime, by: 5))
            return .handled
        }
        .inspector(isPresented: $showNotes) {
            if let video = single {
                NotesPane(video: video)
                    .inspectorColumnWidth(min: 260, ideal: 320, max: 480)
            }
        }
        .navigationTitle(session.title)
        .onReceive(ticker) { _ in flush() }
        .onDisappear {
            flush()
            model.playback.flush()
        }
        .toolbar {
            ToolbarItemGroup {
                speedMenu
                if let video = single {
                    if !chapters.isEmpty {
                        chaptersMenu
                    }
                    Toggle(isOn: $showTranscript) {
                        Label("Transcript", systemImage: "sidebar.leading")
                    }
                    .toggleStyle(.button)
                    .help("Show or hide the transcript")

                    SaveMenu(video: video)

                    Toggle(isOn: $showNotes) {
                        Label("Notes", systemImage: "sidebar.trailing")
                    }
                    .toggleStyle(.button)
                    .help("Show or hide your notes")
                }
            }
        }
    }

    private var speedMenu: some View {
        Menu {
            ForEach(playbackRates, id: \.self) { option in
                Button {
                    rate = option
                    bridge.setRate(option)
                } label: {
                    if option == rate {
                        Label(rateLabel(option), systemImage: "checkmark")
                    } else {
                        Text(rateLabel(option))
                    }
                }
            }
        } label: {
            Label(rateLabel(rate), systemImage: "speedometer")
        }
        .help("Playback speed")
    }

    private var chaptersMenu: some View {
        Menu {
            ForEach(Array(chapters.enumerated()), id: \.offset) { _, chapter in
                Button(chapter.title) { jump(to: chapter.start) }
            }
        } label: {
            Label("Chapters", systemImage: "list.bullet.indent")
        }
        .help("Jump to a chapter")
    }

    /// Seeks the embed and updates the local time at once, so a quick second key press starts from the right place.
    private func jump(to seconds: Int) {
        bridge.seek(to: seconds)
        currentTime = Double(seconds)
    }

    private func flush() {
        var target = Int(Date().timeIntervalSince(started))
        if runtime > 0 { target = min(target, runtime) }
        let delta = target - flushedSeconds
        guard delta > 0, let first = session.videos.first else { return }
        model.viewing.record(WatchSession(
            videoID: first.id,
            title: session.title,
            channel: first.channel,
            folderID: session.folderID,
            startedAt: Date().addingTimeInterval(-Double(delta)),
            seconds: delta,
            channelID: first.channelID
        ))
        flushedSeconds = target
    }
}

/// Lets SwiftUI views talk to the embedded player. Commands go through YouTube's embed API via postMessage.
@MainActor
final class PlayerBridge {
    weak var web: WKWebView?

    func seek(to seconds: Int) {
        command("seekTo", args: "[\(seconds), true]")
    }

    func setRate(_ rate: Double) {
        command("setPlaybackRate", args: "[\(rate)]")
    }

    func play() {
        command("playVideo", args: "[]")
    }

    func pause() {
        command("pauseVideo", args: "[]")
    }

    /// `args` is already-formatted JavaScript array text. `name` is a fixed embed API function name.
    private func command(_ name: String, args: String) {
        let js = """
        (function () {
          var f = document.querySelector('iframe');
          if (f && f.contentWindow) {
            f.contentWindow.postMessage(JSON.stringify({ event: 'command', func: '\(name)', args: \(args) }), '*');
          }
        })();
        """
        web?.evaluateJavaScript(js)
    }
}

/// YouTube's privacy-enhanced embed in WKWebView. The first ID plays, and `playlist=` queues the rest.
/// `start` resumes the first video. Playback time and state come back through the embed API's infoDelivery events.
struct EmbeddedPlayer: NSViewRepresentable {
    let videoIDs: [String]
    let bridge: PlayerBridge
    var startSeconds: Int?
    /// Called with the playback time in seconds, and the embed's playerState when it reported one.
    var onStatus: ((Double, Int?) -> Void)?

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        // Nothing persists: no cookies, history, or sign-in state carried between sessions.
        config.websiteDataStore = .nonPersistent()
        config.mediaTypesRequiringUserActionForPlayback = []
        config.allowsAirPlayForMediaPlayback = true
        config.userContentController.add(context.coordinator, name: "position")
        let web = WKWebView(frame: .zero, configuration: config)
        web.navigationDelegate = context.coordinator
        web.uiDelegate = context.coordinator
        bridge.web = web
        return web
    }

    func updateNSView(_ web: WKWebView, context: Context) {
        context.coordinator.onStatus = onStatus
        guard context.coordinator.loaded != videoIDs, let first = videoIDs.first else { return }
        context.coordinator.loaded = videoIDs

        var src = "https://www.youtube-nocookie.com/embed/\(first)?autoplay=1&playsinline=1&rel=0&modestbranding=1&enablejsapi=1"
        if let startSeconds, startSeconds > 0 { src += "&start=\(startSeconds)" }
        let rest = videoIDs.dropFirst()
        if !rest.isEmpty { src += "&playlist=" + rest.joined(separator: ",") }

        // Asks the embed for playback time every few seconds and forwards it to Swift, with its play state.
        let html = """
        <!doctype html><html><head><meta name="viewport" content="width=device-width">
        <style>html,body{margin:0;height:100%;background:#000;overflow:hidden}
        iframe{position:fixed;inset:0;width:100%;height:100%;border:0}</style></head>
        <body><iframe id="player" src="\(src)"
          allow="autoplay; fullscreen; picture-in-picture; encrypted-media; accelerometer; gyroscope"
          allowfullscreen></iframe>
        <script>
          var frame = document.getElementById('player');
          window.addEventListener('message', function (e) {
            if (String(e.origin).indexOf('youtube') === -1) return;
            var d = e.data;
            try { if (typeof d === 'string') d = JSON.parse(d); } catch (err) { return; }
            if (d && d.event === 'infoDelivery' && d.info && typeof d.info.currentTime === 'number') {
              window.webkit.messageHandlers.position.postMessage({
                time: d.info.currentTime,
                state: typeof d.info.playerState === 'number' ? d.info.playerState : null
              });
            }
          });
          function listen() {
            if (frame.contentWindow) frame.contentWindow.postMessage(JSON.stringify({ event: 'listening' }), '*');
          }
          frame.addEventListener('load', listen);
          setInterval(listen, 3000);
        </script></body></html>
        """
        web.loadHTMLString(html, baseURL: URL(string: "https://ytclient.local/"))
    }

    final class Coordinator: NSObject, WKScriptMessageHandler, WKNavigationDelegate, WKUIDelegate {
        var loaded: [String]?
        var onStatus: ((Double, Int?) -> Void)?

        /// Links the user follows, and new windows, leave for the browser. The embed's own frames load as normal.
        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let url = navigationAction.request.url else {
                decisionHandler(.cancel)
                return
            }
            let isUserLink = navigationAction.navigationType == .linkActivated
            let isTopLevel = navigationAction.targetFrame?.isMainFrame ?? true
            if (isTopLevel || isUserLink) && !EmbedPolicy.allowsInside(url) {
                NSWorkspace.shared.open(url)
                decisionHandler(.cancel)
            } else {
                decisionHandler(.allow)
            }
        }

        /// "Open in new window" and links with target=_blank. Hand them to the browser.
        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                     for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if let url = navigationAction.request.url {
                NSWorkspace.shared.open(url)
            }
            return nil
        }

        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            guard let body = message.body as? [String: Any],
                  let time = (body["time"] as? NSNumber)?.doubleValue else { return }
            onStatus?(time, (body["state"] as? NSNumber)?.intValue)
        }
    }
}
