package app.smriti.ui.scene

import android.app.Activity
import android.content.Context
import android.graphics.Color
import android.util.Log
import android.view.View
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.webkit.WebView
import android.widget.FrameLayout
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory

/**
 * Watches the frame rate of a scene: when it stays under half of what was asked for two 4-second spells
 * in a row (not counting paused time or the first spell), the app is told.
 */
private const val WATCH = """(function(){if(window.__smritiWatch)return;window.__smritiWatch=1;
var want=+new URLSearchParams(location.search).get('fps')||30,n=0,slow=0,t0=Date.now(),first=true,held=false,L=window.SmritiLive||{},p=L.pause,r=L.resume;
if(p)L.pause=function(){held=true;return p.apply(L,arguments)};
if(r)L.resume=function(){held=false;n=0;t0=Date.now();return r.apply(L,arguments)};
(function f(){n++;requestAnimationFrame(f)})();
setInterval(function(){var now=Date.now(),fps=n*1000/Math.max(1,now-t0);n=0;t0=now;
if(held||document.hidden){slow=0;return}try{SmritiAndroid.onFps(fps)}catch(e){}if(first){first=false;return}
if(fps<want*.5){if(++slow>=2){slow=0;try{SmritiAndroid.onSlow(fps)}catch(e){}}}else slow=0},4000)})()"""

/**
 * One scene in [box], from its loading to its end. It tells Flutter through [send]: "ready" (its first picture is on
 * screen), "reload" (it is being loaded again and will be ready again soon) and "fail" (still pictures have to take over).
 */
class SceneHost(
    private val ctx: Context, private val box: FrameLayout, private val id: String, private val still: Boolean,
    private var playing: Boolean, private val drill: Activity?, private val send: (String) -> Unit,
) {
    private var scene: SceneView? = null
    private var over = false
    private var stops = 0
    // A 15-second preview shares the screen with a page of the app, so it is drawn a step lighter, and never counts against the drill.
    private var level = ScenePool.level(ctx, id).let { if (drill != null) it else maxOf(1, it) }

    init {
        if (ScenePool.stillOnly(id)) box.post { if (!over) send("fail") }
        else start { ScenePool.take(ctx, url(), drill) }
    }

    /** Making a web view fails while Android is updating it, or when a phone has none: then still pictures show. */
    private fun start(make: () -> SceneView) {
        val s = runCatching(make).onFailure { Log.w("SMRITI", "scene $id: no web view", it) }.getOrNull()
        if (s != null) show(s) else box.post { if (!over) send("fail") }
    }

    private fun url() = ScenePool.url(ctx, id, still, level)

    private fun show(s: SceneView) {
        scene = s
        // A scene another screen has already shown starts again from its first frame.
        if (s.shown && s.bridge.ready) js("window.SmritiLive && SmritiLive.restart && SmritiLive.restart()")
        s.shown = true
        s.bridge.listener = { if (scene === s) ready() }
        s.bridge.onFail = { if (scene === s) fail() }
        s.bridge.onSlow = { fps -> if (scene === s) slow(fps) }
        s.bridge.onGone = { if (scene === s) gone() }
        s.bridge.onTight = { if (scene === s) tight() }
        s.bridge.onLost = { if (scene === s) again("graphics lost") }
        if (s.view.parent !== box) {
            (s.view.parent as? android.view.ViewGroup)?.removeView(s.view)
            box.addView(s.view, FrameLayout.LayoutParams(MATCH_PARENT, MATCH_PARENT))
        }
        if (s.bridge.failed || s.dead) box.post { if (scene === s) fail() } else if (s.bridge.ready) box.post { if (scene === s) ready() }
    }

    private fun js(code: String) { scene?.takeIf { !it.dead }?.view?.let { runCatching { it.evaluateJavascript(code, null) } } }

    private fun apply() {
        if (scene?.bridge?.ready == true && !still)
            js(if (playing) "window.SmritiLive && SmritiLive.resume()" else "window.SmritiLive && SmritiLive.pause()")
    }

    fun play(on: Boolean) { playing = on; apply() }

    /** Goes to a moment of the drill (after the scene was loaded again). */
    fun seek(ms: Number) { if (!still) js("window.SmritiLive && SmritiLive.seek && SmritiLive.seek(${ms.toLong()})") }

    private fun ready() {
        val s = scene ?: return
        if (!still) js(WATCH)
        apply()
        // The page has drawn, but the phone may not have shown it yet; until it has, there would be only black behind the still
        // picture. On a locked screen nothing is shown at all, so it does not wait for ever.
        var told = false
        val tell = Runnable { if (!told && scene === s && !over) { told = true; send("ready") } }
        s.view.postVisualStateCallback(1, object : WebView.VisualStateCallback() {
            override fun onComplete(requestId: Long) { box.postOnAnimation { box.postOnAnimation(tell) } }
        })
        box.postDelayed(tell, 4000)
    }

    /** The phone can't keep the picture moving: draw it lighter; only when it hardly moves at its lightest, stop it. */
    private fun slow(fps: Double) {
        Log.i("SMRITI", "scene $id slow: %.1f fps at level $level".format(java.util.Locale.US, fps))
        if (level < ScenePool.LIGHTEST) {
            level++
            if (drill != null) ScenePool.lighter(ctx, id)
            again("lighter")
        } else if (fps < 5) fail()
    }

    /** Memory ran out: one more try, drawn lighter; the drill, its timer and its music go on meanwhile. */
    private fun gone() {
        if (stops++ > 0) return fail()
        level = minOf(ScenePool.LIGHTEST, level + 1)
        if (drill != null) ScenePool.lighter(ctx, id)
        again("stopped by Android")
    }

    private fun tight() {
        if (level == ScenePool.LIGHTEST) return
        level = ScenePool.LIGHTEST
        again("memory low")
    }

    /** Back on screen: Android may have thrown away what the hidden picture had drawn. */
    fun back() = again("back on screen", 300)

    private fun again(why: String, after: Long = 700) {
        val s = scene ?: return
        Log.i("SMRITI", "scene $id loaded again ($why), level $level")
        send("reload")
        // Flutter fades the scene's still picture in first, so nothing goes black meanwhile.
        box.postDelayed({ if (scene === s && !over) { box.removeAllViews(); scene = null; start { ScenePool.reload(ctx, s, url()) } } }, after)
    }

    private fun fail() {
        Log.i("SMRITI", "scene $id: still pictures")
        scene?.let { ScenePool.giveUp(id, it, drill != null) }
        scene = null
        send("fail")
    }

    fun close() {
        over = true
        val s = scene ?: return
        scene = null
        s.bridge.listener = null; s.bridge.onFail = null; s.bridge.onSlow = null; s.bridge.onLost = null; s.bridge.onGone = null; s.bridge.onTight = null
        // the drill screen's own scene lives on, held still, for its next screen; any other is let go now
        if (s.owner == null) { box.removeAllViews(); s.destroy() }
        else runCatching { s.view.evaluateJavascript("window.SmritiLive && SmritiLive.pause()", null) }
    }
}

/**
 * The drill's scene, full screen, straight on the phone's screen underneath the Flutter drawing (whose window is see-through
 * there). Android puts the two together itself, so no frame of the scene passes through Flutter: it runs as in a native app.
 */
class SceneStage(private val activity: Activity, messenger: BinaryMessenger) : MethodChannel.MethodCallHandler {
    val box = FrameLayout(activity).apply { setBackgroundColor(Color.BLACK) }
    private val channel = MethodChannel(messenger, "smriti/stage").also { it.setMethodCallHandler(this) }
    private var host: SceneHost? = null
    private var token = -1

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        val mine = call.argument<Int>("token") ?: -1
        when (call.method) {
            "show" -> {
                host?.close()
                token = mine
                host = SceneHost(activity, box, call.argument<String>("id") ?: "supremesoul", call.argument<Boolean>("still") == true,
                    call.argument<Boolean>("playing") != false, activity) { channel.invokeMethod(it, mine) }
            }
            // A screen that has given way to the next one no longer has a say.
            "playing" -> if (mine == token) host?.play(call.argument<Boolean>("on") == true)
            "seek" -> if (mine == token) host?.seek(call.argument<Number>("ms") ?: 0)
            "again" -> if (mine == token) host?.back()
            "hide" -> if (mine == token) { host?.close(); host = null }
            else -> return result.notImplemented()
        }
        result.success(null)
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
        host?.close(); host = null
    }
}

/** A scene inside a page of the app (the 15-second preview), as a Flutter platform view ("smriti/scene"). */
object SceneViews {
    fun register(engine: FlutterEngine) {
        engine.platformViewsController.registry.registerViewFactory("smriti/scene",
            object : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
                override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
                    val m = args as? Map<*, *>
                    return LiveSceneView(context, engine.dartExecutor.binaryMessenger, viewId,
                        m?.get("id") as? String ?: "supremesoul", m?.get("still") == true, m?.get("playing") != false)
                }
            })
    }
}

private class LiveSceneView(ctx: Context, messenger: BinaryMessenger, viewId: Int, id: String, still: Boolean, playing: Boolean) :
    PlatformView, MethodChannel.MethodCallHandler {
    private val box = FrameLayout(ctx).apply { setBackgroundColor(Color.BLACK) }
    private val channel = MethodChannel(messenger, "smriti/scene/$viewId").also { it.setMethodCallHandler(this) }
    private val host = SceneHost(ctx, box, id, still, playing, null) { channel.invokeMethod(it, null) }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "playing" -> { host.play(call.arguments == true); result.success(null) }
            "seek" -> { host.seek(call.arguments as? Number ?: 0); result.success(null) }
            "again" -> { host.back(); result.success(null) }
            else -> result.notImplemented()
        }
    }

    override fun getView(): View = box

    override fun dispose() {
        channel.setMethodCallHandler(null)
        host.close()
    }
}
