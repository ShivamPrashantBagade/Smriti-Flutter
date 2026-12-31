package app.smriti.ui.scene

import android.annotation.SuppressLint
import android.app.Activity
import android.app.ActivityManager
import android.content.Context
import android.content.MutableContextWrapper
import android.os.Handler
import android.os.Looper
import android.view.View
import android.view.ViewGroup
import android.webkit.JavascriptInterface
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.webkit.WebViewAssetLoader

/**
 * A scene that can't draw on this phone (no WebGL, or a picture that would not load) says so in its message box and stays
 * black. Seen here at once, so the still pictures take over instead.
 */
private const val GAVE_UP = """(function(){var n=0,t=setInterval(function(){var m=document.getElementById('msg');
if(!m){clearInterval(t);return}
if(m.textContent.indexOf('Loading')!==0||++n>55){clearInterval(t);SmritiAndroid.onSlow(0)}},200)})()"""

/** Receives onReady() from the scene (its runtime, or the app adapter added to imported scenes), and onSlow() from the watch. */
class SceneBridge {
    /** The scene has drawn its first picture. Main thread only. */
    var ready = false
        private set
    var listener: (() -> Unit)? = null
    /** Called when the live picture can't go on (the phone is struggling or the picture was stopped). Main thread only. */
    var failed = false
        private set
    var onFail: (() -> Unit)? = null
    private val main = Handler(Looper.getMainLooper())
    @JavascriptInterface fun onReady() { main.post { if (!ready) { ready = true; listener?.invoke() } } }
    @JavascriptInterface fun onFinished() = Unit
    /** The watch saw the picture drawing far too few frames for a while. */
    @JavascriptInterface fun onSlow(fps: Double) { main.post { fail() } }
    fun fail() { if (!failed) { failed = true; onFail?.invoke() } }
}

/** A scene's WebView and the bridge that tells when its first picture is on screen. */
class SceneView(val url: String, val view: WebView, val bridge: SceneBridge, val owner: Activity?) {
    /** Set once a screen has shown it: the next screen that picks it up turns it back to its first frame. */
    var shown = false
    var dead = false
        private set
    fun destroy() {
        if (dead) return
        dead = true
        runCatching {
            (view.parent as? ViewGroup)?.removeView(view)
            view.stopLoading()
            view.destroy()
        }
    }
}

/**
 * Keeps drill scenes quick to open:
 * - [prewarm]: a blank WebView is made while the app is idle, so the browser engine is already running when
 *   a drill opens (the first WebView in a process is by far the slowest to make).
 * - [preload]: a drill screen starts loading its scene in onCreate, before its first frame is even laid out.
 * - the drill's scene belongs to the drill screen, not to the reminder or the session inside it, so when the
 *   reminder's Begin is tapped the session picks up the same, already drawn scene and turns it back to its
 *   very first frame, instead of loading it again behind a black screen.
 */
object ScenePool {
    private var spare: WebView? = null
    private val shared = HashMap<Activity, SceneView>()
    private val main = Handler(Looper.getMainLooper())

    /**
     * Scenes that could not go on in this run of the app (the picture was stopped, or drew far too few frames):
     * they show their still pictures from then on, so the phone is not asked to struggle again.
     */
    val stillOnly = HashSet<String>()

    /** Android warned that memory is critically low: every scene shows its still pictures until the next drill. */
    @Volatile var calm = false

    fun calmDown() {
        if (calm) return
        calm = true
        shared.values.toList().forEach { it.bridge.fail(); it.destroy() }
        shared.clear()
        spare?.let { runCatching { it.destroy() } }
        spare = null
    }

    /** The address of a scene, with the frame rate and pixel density this phone can keep up comfortably. */
    fun url(ctx: Context, id: String, still: Boolean): String {
        val am = ctx.getSystemService(ActivityManager::class.java)
        val lowEnd = am.isLowRamDevice || am.memoryClass < 192
        val heavy = id in setOf("paramdham", "sakash", "3swaroop", "panch", "panch2", "farishta")
        val fps = if (heavy || lowEnd) 24 else 30
        val dpr = when { lowEnd -> "1"; heavy -> "1.25"; else -> "1.5" }
        val res = paintingScale(ctx)
        return "https://appassets.androidplatform.net/assets/flutter_assets/assets/live/scenes/$id.html?fps=$fps&dpr=$dpr" +
            (if (res < 0.99f) "&res=" + String.format(java.util.Locale.US, "%.3f", res) else "") +
            if (still) "&still=1" else ""
    }

    /**
     * The 1080 × 1920 paintings fill the screen (cover): this is the size they are shown at, as a share of 1080 wide,
     * never above 1. A 720 × 1600 phone shows them at 900 × 1600 (0.833); every 1080p or sharper phone at 1 (unchanged).
     */
    fun paintingScale(ctx: Context): Float {
        val (w, h) = runCatching {
            if (android.os.Build.VERSION.SDK_INT >= 30) {
                ctx.getSystemService(android.view.WindowManager::class.java).maximumWindowMetrics.bounds.let { it.width() to it.height() }
            } else {
                val m = android.util.DisplayMetrics()
                @Suppress("DEPRECATION")
                ctx.getSystemService(android.view.WindowManager::class.java).defaultDisplay.getRealMetrics(m)
                m.widthPixels to m.heightPixels
            }
        }.getOrElse { ctx.resources.displayMetrics.let { it.widthPixels to it.heightPixels } }
        val short = minOf(w, h).toFloat()
        val long = maxOf(w, h).toFloat()
        if (short <= 0f) return 1f
        return maxOf(short / 1080f, long / 1920f).coerceIn(0.4f, 1f)
    }

    /** Makes one blank WebView a moment after the screen settles, ready for the next scene. */
    fun prewarm(ctx: Context) {
        if (spare != null) return
        val app = ctx.applicationContext
        main.postDelayed({
            Looper.myQueue().addIdleHandler {
                if (spare == null && !calm) spare = runCatching {
                    WebView(MutableContextWrapper(app)).apply {
                        // if Android stops the pictures' process, this blank view is let go (never the app)
                        webViewClient = object : WebViewClient() {
                            override fun onRenderProcessGone(view: WebView, detail: android.webkit.RenderProcessGoneDetail): Boolean {
                                if (spare === view) spare = null
                                runCatching { view.destroy() }
                                return true
                            }
                        }
                    }
                }.getOrNull()
                false
            }
        }, 1200)
    }

    /** Starts loading [url] for [activity] now; [take] hands it to the first screen that shows it. */
    fun preload(activity: Activity, url: String) {
        if (shared[activity]?.url == url) return
        shared.remove(activity)?.destroy()
        shared[activity] = load(activity, url, activity)
    }

    /** The drill screen's own scene when it is this one, otherwise a new scene for this screen alone. */
    fun take(ctx: Context, url: String): SceneView {
        val activity = ctx.findActivity()
        val s = activity?.let { shared[it] }
        if (s != null && s.url == url) return s
        return load(ctx, url, null)
    }

    /** Lets go of [activity]'s scene (its onDestroy). */
    fun release(activity: Activity) { shared.remove(activity)?.destroy() }

    /** The live picture of [scene] can't go on: it is let go, and its scene shows still pictures from now on. */
    fun giveUp(id: String, scene: SceneView) {
        stillOnly += id
        shared.entries.removeAll { it.value === scene }
        scene.destroy()
    }

    @SuppressLint("SetJavaScriptEnabled")
    private fun load(ctx: Context, url: String, owner: Activity?): SceneView {
        val wv = spare?.also { spare = null; (it.context as MutableContextWrapper).baseContext = ctx }
            ?: WebView(MutableContextWrapper(ctx))
        val loader = WebViewAssetLoader.Builder()
            .addPathHandler("/assets/", WebViewAssetLoader.AssetsPathHandler(ctx.applicationContext))
            .build()
        val bridge = SceneBridge()
        wv.apply {
            layoutParams = ViewGroup.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT)
            setBackgroundColor(android.graphics.Color.BLACK)
            isVerticalScrollBarEnabled = false
            isHorizontalScrollBarEnabled = false
            overScrollMode = View.OVER_SCROLL_NEVER
            isScrollContainer = false
            // A drill's picture never moves under a finger: drags are swallowed, taps still pass through.
            setOnTouchListener { _, e -> e.actionMasked == android.view.MotionEvent.ACTION_MOVE }
            setOnScrollChangeListener { v, x, y, _, _ -> if (x != 0 || y != 0) v.scrollTo(0, 0) }
            importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS
            isFocusable = false
            settings.javaScriptEnabled = true
            settings.allowFileAccess = false
            settings.allowContentAccess = false
            settings.mediaPlaybackRequiresUserGesture = true
            webViewClient = object : WebViewClient() {
                override fun onPageFinished(view: WebView, url: String) { view.evaluateJavascript(GAVE_UP, null) }
                override fun shouldInterceptRequest(view: WebView, request: WebResourceRequest): WebResourceResponse? =
                    loader.shouldInterceptRequest(request.url)
                override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean = true
                // Android may stop the pictures' process when memory runs out. Handled here, only the picture stops:
                // the drill, its timer and music go on with still pictures (unhandled, Android would close the app).
                override fun onRenderProcessGone(view: WebView, detail: android.webkit.RenderProcessGoneDetail): Boolean {
                    runCatching { (view.parent as? ViewGroup)?.removeView(view) }
                    bridge.fail()
                    return true
                }
            }
            addJavascriptInterface(bridge, "SmritiAndroid")
            loadUrl(url)
        }
        return SceneView(url, wv, bridge, owner)
    }
}

internal fun Context.findActivity(): Activity? {
    var c: Context? = this
    while (c is android.content.ContextWrapper) {
        if (c is Activity) return c
        c = c.baseContext
    }
    return null
}
