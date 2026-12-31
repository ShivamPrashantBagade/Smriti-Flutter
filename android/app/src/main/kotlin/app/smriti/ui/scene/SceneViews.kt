package app.smriti.ui.scene

import android.content.Context
import android.graphics.Color
import android.view.View
import android.view.ViewGroup
import android.widget.FrameLayout
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory

/** The live drill scenes as a Flutter platform view ("smriti/scene"): a WebView drawing the scene's own code. */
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

/**
 * Watches the frame rate of a scene: when it stays under 8 frames a second for two 6-second spells
 * in a row (not counting paused time or the first spell), the app changes to still pictures.
 */
private const val WATCH = """(function(){if(window.__smritiWatch)return;window.__smritiWatch=1;
var n=0,slow=0,t0=Date.now(),first=true,held=false,L=window.SmritiLive||{},p=L.pause,r=L.resume;
if(p)L.pause=function(){held=true;return p.apply(L,arguments)};
if(r)L.resume=function(){held=false;n=0;t0=Date.now();return r.apply(L,arguments)};
(function f(){n++;requestAnimationFrame(f)})();
setInterval(function(){var now=Date.now(),fps=n*1000/Math.max(1,now-t0);n=0;t0=now;
if(held||document.hidden){slow=0;return}if(first){first=false;return}
if(fps<8){if(++slow>=2){slow=0;try{SmritiAndroid.onSlow(fps)}catch(e){}}}else slow=0},6000)})()"""

private class LiveSceneView(
    ctx: Context, messenger: BinaryMessenger, viewId: Int,
    private val id: String, private val still: Boolean, private var playing: Boolean,
) : PlatformView, MethodChannel.MethodCallHandler {
    private val box = FrameLayout(ctx).apply { setBackgroundColor(Color.BLACK) }
    private val channel = MethodChannel(messenger, "smriti/scene/$viewId").also { it.setMethodCallHandler(this) }
    private var scene: SceneView? = null
    private val onReady: () -> Unit = { ready() }
    private val onFail: () -> Unit = { fail() }

    init {
        if (id in ScenePool.stillOnly || ScenePool.calm) box.post { channel.invokeMethod("fail", null) }
        else {
            val s = ScenePool.take(ctx, ScenePool.url(ctx, id, still)).also { scene = it }
            // A scene another screen has already shown starts again from its first frame.
            if (s.shown && s.bridge.ready) js("window.SmritiLive && SmritiLive.restart && SmritiLive.restart()")
            s.shown = true
            s.bridge.listener = onReady
            s.bridge.onFail = onFail
            (s.view.parent as? ViewGroup)?.removeView(s.view)
            box.addView(s.view, FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))
            if (s.bridge.failed || s.dead) box.post { fail() } else if (s.bridge.ready) box.post { ready() }
        }
    }

    private fun js(code: String) { scene?.takeIf { !it.dead }?.view?.let { runCatching { it.evaluateJavascript(code, null) } } }

    private fun apply() {
        if (scene?.bridge?.ready == true && !still)
            js(if (playing) "window.SmritiLive && SmritiLive.resume()" else "window.SmritiLive && SmritiLive.pause()")
    }

    private fun ready() {
        if (!still) js(WATCH)
        apply()
        channel.invokeMethod("ready", null)
    }

    /** The live picture can't go on: it is let go, and Flutter shows the scene's still pictures instead. */
    private fun fail() {
        scene?.let { ScenePool.giveUp(id, it) }
        scene = null
        channel.invokeMethod("fail", null)
    }

    override fun onMethodCall(call: io.flutter.plugin.common.MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "playing" -> { playing = call.arguments == true; apply(); result.success(null) }
            else -> result.notImplemented()
        }
    }

    override fun getView(): View = box

    override fun dispose() {
        channel.setMethodCallHandler(null)
        val s = scene ?: return
        scene = null
        if (s.bridge.listener === onReady) s.bridge.listener = null
        if (s.bridge.onFail === onFail) s.bridge.onFail = null
        box.removeAllViews()
        // the drill screen's own scene lives on, held still, for its next screen; any other is let go now
        if (s.owner == null) s.destroy()
        else runCatching { s.view.evaluateJavascript("window.SmritiLive && SmritiLive.pause()", null) }
    }
}
