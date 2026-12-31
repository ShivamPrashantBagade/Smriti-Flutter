package app.smriti

import android.app.Application
import app.smriti.alarm.Notifier
import app.smriti.data.Repo

class SmritiApp : Application() {
    override fun onCreate() {
        super.onCreate()
        CrashLog.install(this)
        Notifier.ensureChannels(this)
        Repo.get(this)
    }
}
