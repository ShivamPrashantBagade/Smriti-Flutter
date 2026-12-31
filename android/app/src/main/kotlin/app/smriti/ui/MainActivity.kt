package app.smriti.ui

import android.content.Intent
import android.os.Bundle
import app.smriti.alarm.Bells
import app.smriti.alarm.MasterOffCtl
import app.smriti.alarm.Scheduler
import app.smriti.data.History
import app.smriti.data.Repo
import app.smriti.ui.drill.DrillActivity
import app.smriti.ui.scene.ScenePool
import app.smriti.ui.scene.SceneViews
import app.smriti.widget.Widgets
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

/** The app's main window: every screen is Flutter; alarms, bells and widgets stay native underneath. */
class MainActivity : FlutterActivity() {
    private var bridge: Bridge? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        Scheduler.rescheduleAll(this)
        Bells.schedule(this)
        Bells.cleanChannels(this)
        // A drill was running when the app was closed or the process died: go back to it.
        val active = Repo.get(this).value.active
        if (savedInstanceState == null && active != null) {
            startActivity(DrillActivity.intent(this, active.drillId, DrillActivity.STAGE_RESUME, active.office))
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        SceneViews.register(flutterEngine)
        bridge = Bridge(this, flutterEngine).also { it.route = intent?.getStringExtra(EXTRA_ROUTE) }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        bridge?.dispose(); bridge = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        intent.getStringExtra(EXTRA_ROUTE)?.let { bridge?.sendRoute(it) }
    }

    override fun onResume() {
        super.onResume()
        runCatching { History.catchUp(this) }
        runCatching { MasterOffCtl.catchUp(this) }
        // Permissions may have changed while away (e.g. exact alarms turned on).
        Scheduler.rescheduleAll(this)
        Bells.schedule(this)
        Widgets.refresh(this)
        ScenePool.prewarm(this)
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        bridge?.onPermissionResult(requestCode)
    }

    companion object {
        const val EXTRA_ROUTE = "route"
    }
}
