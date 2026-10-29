package com.oxwald.platform.location

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.content.Context
import android.content.pm.PackageManager
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.os.Looper
import android.telephony.TelephonyManager
import com.oxwald.platform.permissions.PermissionPolicy
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.PluginRegistry
import java.util.Locale

/**
 * Location without Google Play Services (`oxwald/location`): `android.location.LocationManager` with the PASSIVE and
 * NETWORK providers, plus GPS in road mode while playing when the user granted precise location. COARSE and FINE are
 * requested together (the user may pick approximate only); never background location. Fixes are forwarded to
 * [onFix] and kept in memory only.
 */
class LocationController(private val context: Context) : PluginRegistry.RequestPermissionsResultListener {
    var activity: Activity? = null
    var onFix: ((Fix) -> Unit)? = null

    private val manager = context.getSystemService(Context.LOCATION_SERVICE) as? LocationManager
    private var pending: MethodChannel.Result? = null
    private var listening = false
    private var playing = false
    private var car = false
    private val speeds = ArrayDeque<Double?>()
    private var plan = LocationPolicy.IDLE
    private var best: Fix? = null
    private var previous: Fix? = null

    private val listener = LocationListener { location -> onLocation(location) }

    private fun granted() =
        context.checkSelfPermission(Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED ||
            context.checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED

    private fun precise() =
        context.checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED

    fun status(justRequested: Boolean = false): String {
        val rationale = activity?.shouldShowRequestPermissionRationale(Manifest.permission.ACCESS_COARSE_LOCATION) ?: true
        return PermissionPolicy.stateOf(granted(), justRequested, rationale).wire
    }

    fun request(result: MethodChannel.Result) {
        val a = activity ?: return result.error("no_activity", "Permission requests need a foreground activity", null)
        if (pending != null) return result.error("busy", "A permission request is already running", null)
        if (granted()) return result.success(status())
        pending = result
        a.requestPermissions(
            arrayOf(Manifest.permission.ACCESS_COARSE_LOCATION, Manifest.permission.ACCESS_FINE_LOCATION),
            REQUEST_CODE,
        )
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray): Boolean {
        if (requestCode != REQUEST_CODE) return false
        val r = pending ?: return true
        pending = null
        r.success(status(justRequested = true))
        return true
    }

    private fun toFix(l: Location) = Fix(
        lat = l.latitude,
        lon = l.longitude,
        accuracyM = if (l.hasAccuracy()) l.accuracy.toDouble() else null,
        timeMs = l.time,
        speedMps = if (l.hasSpeed()) l.speed.toDouble() else null,
    )

    private fun onLocation(location: Location) {
        val fix = toFix(location)
        val speed = LocationPolicy.speedOf(previous, fix)
        previous = fix
        speeds.addLast(speed)
        while (speeds.size > LocationPolicy.RECENT_SPEEDS) speeds.removeFirst()
        if (LocationPolicy.isBetter(fix, best)) best = fix
        onFix?.invoke(fix.copy(speedMps = speed))
        applyPlan(currentPlan())
    }

    private fun currentPlan() = LocationPolicy.plan(playing, LocationPolicy.recentSpeed(speeds.toList()), car, precise())

    /** Freshest known fix from the providers (no new measurement), or null. */
    @SuppressLint("MissingPermission")
    fun lastKnown(): Fix? {
        val m = manager
        if (m != null && granted()) {
            for (p in LocationPolicy.providers(IDLE_PLAN, precise())) {
                val loc = try {
                    if (m.isProviderEnabled(p)) m.getLastKnownLocation(p) else null
                } catch (_: Exception) {
                    null
                } ?: continue
                val f = toFix(loc)
                if (LocationPolicy.isBetter(f, best)) best = f
            }
        }
        return best?.takeIf { LocationPolicy.isFresh(it, System.currentTimeMillis()) }
    }

    /** Starts low-power updates; no-op without permission. */
    fun start() {
        listening = true
        register(currentPlan())
    }

    fun stop() {
        listening = false
        try {
            manager?.removeUpdates(listener)
        } catch (_: Exception) {
        }
    }

    /** Playback state: road mode (faster updates) is allowed only while playing. */
    fun setPlaying(value: Boolean, carAudio: Boolean = false) {
        playing = value
        car = carAudio
        applyPlan(if (value) currentPlan() else LocationPolicy.IDLE)
    }

    private fun applyPlan(next: UpdatePlan) {
        if (!listening || next == plan) return
        register(next)
    }

    @SuppressLint("MissingPermission")
    private fun register(next: UpdatePlan) {
        plan = next
        val m = manager ?: return
        if (!granted()) return
        try {
            m.removeUpdates(listener)
        } catch (_: Exception) {
        }
        for (p in LocationPolicy.providers(next, precise())) {
            try {
                if (m.allProviders.contains(p)) {
                    m.requestLocationUpdates(p, next.minTimeMs, next.minDistanceM, listener, Looper.getMainLooper())
                }
            } catch (_: Exception) {
                // Provider vanished or permission revoked: skip.
            }
        }
    }

    /** Offline country: network → SIM → device locale. */
    fun countryIso(): String? {
        val tm = context.getSystemService(Context.TELEPHONY_SERVICE) as? TelephonyManager
        val network = try { tm?.networkCountryIso } catch (_: Exception) { null }
        val sim = try { tm?.simCountryIso } catch (_: Exception) { null }
        return CountryResolver.resolve(network, sim, Locale.getDefault().country)
    }

    fun detach(configChange: Boolean) {
        activity = null
        if (configChange) return
        pending?.error("no_activity", "Activity detached during the permission request", null)
        pending = null
    }

    fun dispose() {
        stop()
        onFix = null
        best = null
        previous = null
        speeds.clear()
    }

    companion object {
        const val REQUEST_CODE = 0x0A5E
        private val IDLE_PLAN = LocationPolicy.IDLE
    }
}
