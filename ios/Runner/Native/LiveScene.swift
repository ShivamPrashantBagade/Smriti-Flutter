import Flutter
import UIKit
import WebKit

/// The live drill scenes as a Flutter platform view ("smriti/scene"): a web view drawing the scene's own code, offline.
final class LiveSceneFactory: NSObject, FlutterPlatformViewFactory {
  private let messenger: FlutterBinaryMessenger
  init(_ m: FlutterBinaryMessenger) { messenger = m }
  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol { FlutterStandardMessageCodec.sharedInstance() }
  func create(withFrame frame: CGRect, viewIdentifier id: Int64, arguments args: Any?) -> FlutterPlatformView {
    let a = args as? [String: Any] ?? [:]
    return LiveSceneView(frame, id, messenger, a["id"] as? String ?? "supremesoul", a["still"] as? Bool ?? false, a["playing"] as? Bool ?? true)
  }
}

/// Watches the frame rate: when it stays under half of what was asked for two 6-second spells in a row, the app is told.
private let watch = """
  (function(){if(window.__smritiWatch)return;window.__smritiWatch=1;
  var want=+new URLSearchParams(location.search).get('fps')||30,n=0,slow=0,t0=Date.now(),first=true,held=false,L=window.SmritiLive||{},p=L.pause,r=L.resume;
  if(p)L.pause=function(){held=true;return p.apply(L,arguments)};
  if(r)L.resume=function(){held=false;n=0;t0=Date.now();return r.apply(L,arguments)};
  (function f(){n++;requestAnimationFrame(f)})();
  setInterval(function(){var now=Date.now(),fps=n*1000/Math.max(1,now-t0);n=0;t0=now;
  if(held||document.hidden){slow=0;return}SmritiAndroid.onFps(fps);if(first){first=false;return}
  if(fps<want*.5){if(++slow>=2){slow=0;SmritiAndroid.onSlow(fps)}}else slow=0},6000)})()
  """

/// A scene that can't draw on this phone (no WebGL, or a picture that would not load) says so in its message box and stays
/// black. Seen here at once, so the still pictures take over instead.
private let gaveUp = """
  (function(){var n=0,t=setInterval(function(){var m=document.getElementById('msg');
  if(!m){clearInterval(t);return}
  if(m.textContent.indexOf('Loading')!==0){clearInterval(t);SmritiAndroid.onCannot()}
  else if(++n>125){clearInterval(t);SmritiAndroid.onSlow(0)}},200)})()
  """

/// The scenes know their host by the Android app's name for it.
private let host = """
  window.SmritiAndroid={onReady:function(){window.webkit.messageHandlers.smriti.postMessage('ready')},onFinished:function(){},
  onSlow:function(f){window.webkit.messageHandlers.smriti.postMessage('slow '+f)},onFps:function(f){window.webkit.messageHandlers.smriti.postMessage('fps '+f)},
  onCannot:function(){window.webkit.messageHandlers.smriti.postMessage('cannot')},onLost:function(){window.webkit.messageHandlers.smriti.postMessage('lost')}};
  """

private final class LiveSceneView: NSObject, FlutterPlatformView, WKScriptMessageHandler, WKNavigationDelegate {
  private let box = UIView()
  private let channel: FlutterMethodChannel
  private var web: WKWebView?
  private var playing: Bool, ready = false, reloading = false, stops = 0
  private let still: Bool, id: String

  /// How light each scene is drawn, 0 (full quality) to 2. When the phone can't keep a scene moving, it is loaded again one step
  /// lighter and goes on from the same moment; still pictures are only the last resort.
  private static var level: [String: Int] = [:]

  init(_ frame: CGRect, _ viewId: Int64, _ messenger: FlutterBinaryMessenger, _ id: String, _ still: Bool, _ playing: Bool) {
    self.playing = playing
    self.still = still
    self.id = id
    channel = FlutterMethodChannel(name: "smriti/scene/\(viewId)", binaryMessenger: messenger)
    super.init()
    box.frame = frame
    box.backgroundColor = .black
    channel.setMethodCallHandler { [weak self] c, r in
      if c.method == "playing" { self?.playing = c.arguments as? Bool ?? true; self?.apply() }
      if c.method == "again" { self?.again() }
      if c.method == "seek", let ms = (c.arguments as? NSNumber)?.int64Value { self?.js("window.SmritiLive && SmritiLive.seek && SmritiLive.seek(\(ms))") }
      r(nil)
    }
    load()
  }

  private func load() {
    let conf = WKWebViewConfiguration()
    conf.setURLSchemeHandler(SceneFiles(), forURLScheme: "smriti-live")
    conf.userContentController.addUserScript(WKUserScript(source: host, injectionTime: .atDocumentStart, forMainFrameOnly: false))
    conf.userContentController.addUserScript(WKUserScript(source: gaveUp, injectionTime: .atDocumentEnd, forMainFrameOnly: true))
    conf.userContentController.add(Weak(self), name: "smriti")
    conf.mediaTypesRequiringUserActionForPlayback = []
    conf.allowsInlineMediaPlayback = true
    let w = WKWebView(frame: box.bounds, configuration: conf)
    w.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    w.isOpaque = true
    w.backgroundColor = .black
    w.scrollView.backgroundColor = .black
    w.scrollView.isScrollEnabled = false
    w.scrollView.contentInsetAdjustmentBehavior = .never
    w.isUserInteractionEnabled = false
    w.navigationDelegate = self
    box.addSubview(w)
    web = w
    let level = Self.level[id] ?? 0, px = UIScreen.main.nativeBounds.size
    let cover = min(1, max(min(px.width, px.height) / 1080, max(px.width, px.height) / 1920)) * [1, 0.75, 0.55][level]
    let q = "fps=\([30, 24, 20][level])&dpr=\(["1.5", "1", "0.8"][level])" + (cover < 0.99 ? String(format: "&res=%.3f", locale: Locale(identifier: "en_US_POSIX"), Double(cover)) : "") + (still ? "&still=1" : "")
    w.load(URLRequest(url: URL(string: "smriti-live://app/scenes/\(id).html?\(q)")!))
  }

  func view() -> UIView { box }

  private func js(_ s: String) { web?.evaluateJavaScript(s, completionHandler: nil) }
  private func apply() {
    if ready, !still { js(playing ? "window.SmritiLive && SmritiLive.resume()" : "window.SmritiLive && SmritiLive.pause()") }
  }

  func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage) {
    guard web != nil, m.webView === web else { return }
    let msg = (m.body as? String ?? "").split(separator: " ").map(String.init), fps = msg.count > 1 ? Double(msg[1]) ?? 0 : 0
    switch msg.first {
    case "ready": break
    case "fps": return NSLog("SMRITI scene %@ %.1f fps", id, fps)
    case "lost": return again()
    case "cannot": return fail()
    case "slow":
      let level = Self.level[id] ?? 0
      NSLog("SMRITI scene %@ slow: %.1f fps at level %d", id, fps, level)
      if level < 2 { Self.level[id] = level + 1; again() } else if fps < 5 { fail() }
      return
    default: return
    }
    guard !ready else { return }
    ready = true
    if !still { js(watch) }
    apply()
    channel.invokeMethod("ready", arguments: nil)
  }

  /// Loads the scene again. Flutter shows its still picture meanwhile, then sends it to the moment the drill has reached.
  private func again() {
    guard !reloading else { return }
    reloading = true
    channel.invokeMethod("reload", arguments: nil)
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { [weak self] in
      guard let self, let old = self.web else { return }
      self.reloading = false
      self.ready = false
      self.web = nil
      old.stopLoading()
      old.removeFromSuperview()
      self.load()
    }
  }

  /// The live picture can't go on: Flutter shows the scene's still pictures instead.
  private func fail() {
    web?.removeFromSuperview()
    web = nil
    channel.invokeMethod("fail", arguments: nil)
  }
  /// iOS stops the picture's own process now and then, mostly while the app is in the background: it is started again, twice at most.
  func webViewWebContentProcessDidTerminate(_ w: WKWebView) {
    stops += 1
    stops <= 2 ? again() : fail()
  }
  func webView(_ w: WKWebView, didFailProvisionalNavigation n: WKNavigation!, withError e: Error) { fail() }

  /// The web view keeps its message handler alive, so it gets a weak one.
  private final class Weak: NSObject, WKScriptMessageHandler {
    weak var to: LiveSceneView?
    init(_ v: LiveSceneView) { to = v }
    func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage) { to?.userContentController(c, didReceive: m) }
  }
}

/// Serves smriti-live://app/… from the app's own assets/live folder.
private final class SceneFiles: NSObject, WKURLSchemeHandler {
  private static let root = Bundle.main.bundleURL.appendingPathComponent(FlutterDartProject.lookupKey(forAsset: "assets/live")).standardizedFileURL
  func webView(_ w: WKWebView, start task: WKURLSchemeTask) {
    guard let url = task.request.url else { return }
    let file = Self.root.appendingPathComponent(url.path).standardizedFileURL
    guard file.path.hasPrefix(Self.root.path), let data = try? Data(contentsOf: file) else { return task.didFailWithError(URLError(.fileDoesNotExist)) }
    let type = ["html": "text/html; charset=utf-8", "js": "text/javascript", "css": "text/css", "png": "image/png", "webp": "image/webp", "jpg": "image/jpeg", "svg": "image/svg+xml"][file.pathExtension] ?? "application/octet-stream"
    task.didReceive(HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": type, "Content-Length": "\(data.count)", "Access-Control-Allow-Origin": "*"])!)
    task.didReceive(data)
    task.didFinish()
  }
  func webView(_ w: WKWebView, stop task: WKURLSchemeTask) {}
}
