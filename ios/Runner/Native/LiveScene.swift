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

/// Watches the frame rate: under 8 frames a second for two 6-second spells in a row, the app changes to still pictures.
private let watch = """
  (function(){if(window.__smritiWatch)return;window.__smritiWatch=1;
  var n=0,slow=0,t0=Date.now(),first=true,held=false,L=window.SmritiLive||{},p=L.pause,r=L.resume;
  if(p)L.pause=function(){held=true;return p.apply(L,arguments)};
  if(r)L.resume=function(){held=false;n=0;t0=Date.now();return r.apply(L,arguments)};
  (function f(){n++;requestAnimationFrame(f)})();
  setInterval(function(){var now=Date.now(),fps=n*1000/Math.max(1,now-t0);n=0;t0=now;
  if(held||document.hidden){slow=0;return}if(first){first=false;return}
  if(fps<8){if(++slow>=2){slow=0;SmritiAndroid.onSlow(fps)}}else slow=0},6000)})()
  """

/// A scene that can't draw on this phone (no WebGL, or a picture that would not load) says so in its message box and stays
/// black. Seen here at once, so the still pictures take over instead.
private let gaveUp = """
  (function(){var n=0,t=setInterval(function(){var m=document.getElementById('msg');
  if(!m){clearInterval(t);return}
  if(m.textContent.indexOf('Loading')!==0||++n>55){clearInterval(t);SmritiAndroid.onSlow(0)}},200)})()
  """

/// The scenes know their host by the Android app's name for it.
private let host = """
  window.SmritiAndroid={onReady:function(){window.webkit.messageHandlers.smriti.postMessage('ready')},onFinished:function(){},
  onSlow:function(){window.webkit.messageHandlers.smriti.postMessage('slow')}};
  """

private final class LiveSceneView: NSObject, FlutterPlatformView, WKScriptMessageHandler, WKNavigationDelegate {
  private let box = UIView()
  private let channel: FlutterMethodChannel
  private var web: WKWebView?
  private var playing: Bool, ready = false
  private let still: Bool

  init(_ frame: CGRect, _ viewId: Int64, _ messenger: FlutterBinaryMessenger, _ id: String, _ still: Bool, _ playing: Bool) {
    self.playing = playing
    self.still = still
    channel = FlutterMethodChannel(name: "smriti/scene/\(viewId)", binaryMessenger: messenger)
    super.init()
    box.frame = frame
    box.backgroundColor = .black
    channel.setMethodCallHandler { [weak self] c, r in
      if c.method == "playing" { self?.playing = c.arguments as? Bool ?? true; self?.apply() }
      r(nil)
    }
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
    w.load(URLRequest(url: URL(string: "smriti-live://app/scenes/\(id).html?fps=30&dpr=1.5\(still ? "&still=1" : "")")!))
  }

  func view() -> UIView { box }

  private func js(_ s: String) { web?.evaluateJavaScript(s, completionHandler: nil) }
  private func apply() {
    if ready, !still { js(playing ? "window.SmritiLive && SmritiLive.resume()" : "window.SmritiLive && SmritiLive.pause()") }
  }

  func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage) {
    guard web != nil else { return }
    if m.body as? String == "slow" { return fail() }
    guard !ready else { return }
    ready = true
    if !still { js(watch) }
    apply()
    channel.invokeMethod("ready", arguments: nil)
  }

  /// The live picture can't go on: Flutter shows the scene's still pictures instead.
  private func fail() {
    web?.removeFromSuperview()
    web = nil
    channel.invokeMethod("fail", arguments: nil)
  }
  func webViewWebContentProcessDidTerminate(_ w: WKWebView) { fail() }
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
