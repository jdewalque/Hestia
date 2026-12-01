package com.hestia.hestia

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        createAlertChannels()
    }

    /**
     * Canaux des notifications envoyées par le serveur (server/src/fcm.js).
     * Ils doivent exister avant la première alerte : sans eux, Android range
     * la notification dans un canal par défaut, qui ne s'affiche pas en
     * bandeau. L'utilisateur peut ensuite les régler dans les paramètres du
     * téléphone, par exemple pour passer outre « Ne pas déranger ».
     */
    private fun createAlertChannels() {
        val manager = getSystemService(NotificationManager::class.java) ?: return
        manager.createNotificationChannel(
            NotificationChannel("alertes", "Alertes", NotificationManager.IMPORTANCE_HIGH).apply {
                description = "Un proche a appuyé sur le bouton de son bijou."
                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                enableVibration(true)
                vibrationPattern = longArrayOf(0, 600, 300, 600, 300, 600)
            },
        )
        manager.createNotificationChannel(
            NotificationChannel("essais", "Alertes de test", NotificationManager.IMPORTANCE_DEFAULT).apply {
                description = "Essais lancés depuis l'application du porteur."
            },
        )
    }
}
