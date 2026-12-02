package it.scado.notify

import android.content.Context
import androidx.work.CoroutineWorker
import androidx.work.ExistingWorkPolicy
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import it.scado.ScadoApp
import it.scado.data.AppSettings
import it.scado.util.Dates
import kotlinx.coroutines.flow.first
import java.time.Duration
import java.time.LocalDateTime
import java.util.concurrent.TimeUnit

/**
 * Riepilogo quotidiano (facoltativo): all'orario delle notifiche dice cosa è
 * scaduto, cosa scade oggi e nei prossimi giorni. Si riprogramma da solo.
 */
class DailySummaryWorker(context: Context, params: WorkerParameters) : CoroutineWorker(context, params) {

    override suspend fun doWork(): Result {
        val c = (applicationContext as ScadoApp).container
        val settings = c.settingsRepo.settings.first()
        if (!settings.dailySummary) return Result.success()
        try {
            val uid = c.auth.currentUser?.uid
            val hid = uid?.let { c.householdRepo.fetchHouseholdId(it) }
            if (hid != null) {
                val products = c.productRepo.fetchOnce(hid).sortedBy { it.expiryEpochDay }
                val soon = products.filter { Dates.daysLeft(it.expiryEpochDay) <= 3 }
                if (soon.isNotEmpty()) {
                    val lines = soon.take(8).map { "${it.label} · ${Dates.shortRelative(it.expiryEpochDay)}" }
                    val expired = soon.count { Dates.daysLeft(it.expiryEpochDay) < 0 }
                    val today = soon.count { Dates.daysLeft(it.expiryEpochDay) == 0L }
                    val title = buildList {
                        if (expired > 0) add("$expired scadut${if (expired == 1) "o" else "i"}")
                        if (today > 0) add("$today oggi")
                        val next = soon.size - expired - today
                        if (next > 0) add("$next nei prossimi giorni")
                    }.joinToString(", ")
                    Notifications.showSummary(applicationContext, "Nel frigo: $title", lines, soon.size - lines.size)
                }
            }
        } catch (_: Exception) {
            // Senza rete pazienza: il riepilogo tornerà domani.
        }
        schedule(applicationContext, settings)
        return Result.success()
    }

    companion object {
        private const val NAME = "scado_daily_summary"

        /** Programma (o cancella) il prossimo riepilogo in base alle impostazioni. */
        fun schedule(context: Context, settings: AppSettings) {
            val wm = WorkManager.getInstance(context)
            if (!settings.dailySummary) {
                wm.cancelUniqueWork(NAME)
                return
            }
            val now = LocalDateTime.now()
            var next = now.toLocalDate().atTime(settings.notifyHour, settings.notifyMinute)
            if (!next.isAfter(now.plusMinutes(1))) next = next.plusDays(1)
            val request = OneTimeWorkRequestBuilder<DailySummaryWorker>()
                .setInitialDelay(Duration.between(now, next).toMillis(), TimeUnit.MILLISECONDS)
                .build()
            wm.enqueueUniqueWork(NAME, ExistingWorkPolicy.REPLACE, request)
        }
    }
}
