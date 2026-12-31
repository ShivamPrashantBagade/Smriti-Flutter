package app.smriti.ui.drill

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.PowerManager
import android.provider.Settings
import android.view.ViewGroup
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.WindowManager
import app.smriti.CrashLog
import app.smriti.alarm.Bells
import app.smriti.data.Repo
import app.smriti.data.Scenes
import app.smriti.data.findDrill
import app.smriti.ui.Bridge
import app.smriti.ui.scene.ScenePool
import app.smriti.ui.scene.SceneStage
import app.smriti.ui.scene.SceneViews
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.android.RenderMode
import io.flutter.embedding.android.TransparencyMode
import io.flutter.embedding.engine.FlutterEngine

/**
 * Hosts the drill moment: full-screen reminder → session → completion, over the lock screen, in a task of its own
 * that never stays in the recent-apps list. The screens are Flutter (entry point drillMain in lib/main.dart).
 */
class DrillActivity : FlutterActivity() {
    private var bridge: Bridge? = null

    private var stage: SceneStage? = null

    override fun getDartEntrypointFunctionName(): String = "drillMain"

    // Flutter draws on a see-through surface above the scene (see SceneStage).
    override fun getRenderMode(): RenderMode = RenderMode.surface
    override fun getTransparencyMode(): TransparencyMode = TransparencyMode.transparent

    override fun onCreate(savedInstanceState: Bundle?) {
        CrashLog.screen = "drill"
        if (Build.VERSION.SDK_INT >= 27) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
        } else @Suppress("DEPRECATION") {
            window.addFlags(WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON)
            // Android 8.0 leaves the screen dark with the window flag alone, so it is woken by hand.
            runCatching {
                getSystemService(PowerManager::class.java).newWakeLock(
                    PowerManager.SCREEN_BRIGHT_WAKE_LOCK or PowerManager.ACQUIRE_CAUSES_WAKEUP, "smriti:drill").acquire(5_000L)
            }
        }
        ScenePool.newDrill()
        Bells.stopRinging(this)  // a drill always has the moment to itself
        preloadScene()
        super.onCreate(savedInstanceState)
        stage?.let {
            findViewById<ViewGroup>(android.R.id.content).addView(it.box, 0, ViewGroup.LayoutParams(MATCH_PARENT, MATCH_PARENT))
            ScenePool.warm(this, it.box)
        }
    }

    /** Starts drawing the drill's scene now, so it is ready (or nearly) by the time the screen is shown. */
    private fun preloadScene() {
        val repo = Repo.get(this).value
        val id = intent?.getStringExtra(EXTRA_ID) ?: repo.active?.drillId ?: return
        val live = Scenes.of((repo.findDrill(this, id) ?: return).theme).live ?: return
        if (ScenePool.stillOnly(live)) return
        val still = Settings.Global.getFloat(contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f
        runCatching { ScenePool.preload(this, ScenePool.url(this, live, still)) }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        SceneViews.register(flutterEngine)
        stage = SceneStage(this, flutterEngine.dartExecutor.binaryMessenger)
        bridge = Bridge(this, flutterEngine).also { it.drill = args(intent) }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        bridge?.dispose(); bridge = null
        stage?.dispose(); stage = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        Bells.stopRinging(this)
        preloadScene()
        bridge?.sendDrill(args(intent))
    }

    private fun args(i: Intent?): Map<String, Any?> = mapOf(
        "id" to i?.getStringExtra(EXTRA_ID),
        "stage" to (i?.getIntExtra(EXTRA_STAGE, STAGE_REMINDER) ?: STAGE_REMINDER),
        "office" to (i?.getBooleanExtra(EXTRA_OFFICE, false) ?: false),
        "direct" to (i?.getBooleanExtra(EXTRA_DIRECT, false) ?: false),
        "at" to (i?.getLongExtra(EXTRA_AT, 0L) ?: 0L),
        // Opened again from the recent-apps list: it replays the intent that first opened this screen.
        "recents" to (((i?.flags ?: 0) and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY) != 0),
    )

    /** An old reminder or a finished drill can't be opened again from the recent-apps list. */
    override fun finish() = super.finishAndRemoveTask()

    override fun onStart() { super.onStart(); visible = true }
    override fun onStop() { visible = false; super.onStop() }
    override fun onDestroy() { ringingStage = false; ScenePool.release(this); super.onDestroy() }

    @Suppress("DEPRECATION")
    override fun onTrimMemory(level: Int) {
        super.onTrimMemory(level)
        if (level == TRIM_MEMORY_RUNNING_CRITICAL) ScenePool.tight()
    }

    companion object {
        const val EXTRA_ID = "drill_id"
        const val EXTRA_STAGE = "stage"
        const val EXTRA_OFFICE = "office"
        const val EXTRA_DIRECT = "direct"
        const val EXTRA_AT = "at"
        const val STAGE_REMINDER = 0
        const val STAGE_SESSION = 1
        const val STAGE_RESUME = 2

        @Volatile private var visible = false
        /** Set by the screen: a reminder is showing, or a drill is running and not paused. */
        @Volatile var ringingStage = false

        /** A drill reminder or running drill is on screen; Smriti Bells keep quiet meanwhile. A paused drill does not. */
        val onScreen: Boolean get() = visible && ringingStage

        fun intent(ctx: Context, drillId: String, stage: Int, office: Boolean = false, direct: Boolean = false): Intent =
            Intent(ctx, DrillActivity::class.java)
                .setData(Uri.parse("smriti://drill/$drillId/$stage"))
                .putExtra(EXTRA_ID, drillId)
                .putExtra(EXTRA_STAGE, stage)
                .putExtra(EXTRA_OFFICE, office)
                .putExtra(EXTRA_DIRECT, direct)
                .putExtra(EXTRA_AT, System.currentTimeMillis())
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
    }
}
