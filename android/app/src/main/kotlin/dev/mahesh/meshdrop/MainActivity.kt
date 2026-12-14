package dev.mahesh.meshdrop

import android.Manifest
import android.app.ActivityManager
import android.app.AppOpsManager
import android.app.usage.UsageEvents
import android.app.usage.UsageStatsManager
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.wifi.WifiManager
import android.os.BatteryManager
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.os.Process
import android.os.StatFs
import android.os.SystemClock
import android.provider.Settings
import androidx.activity.result.ActivityResultLauncher
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.health.connect.client.HealthConnectClient
import androidx.health.connect.client.PermissionController
import androidx.health.connect.client.permission.HealthPermission
import androidx.health.connect.client.records.DistanceRecord
import androidx.health.connect.client.records.StepsRecord
import androidx.health.connect.client.request.AggregateRequest
import androidx.health.connect.client.time.TimeRangeFilter
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.text.SimpleDateFormat
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.util.Calendar
import java.util.Date
import java.util.Locale

class MainActivity : FlutterFragmentActivity(), SensorEventListener {
    private val channelName = "dev.mahesh.meshdrop/platform"
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private val mainHandler = Handler(Looper.getMainLooper())
    private var platformChannel: MethodChannel? = null
    private var multicastLock: WifiManager.MulticastLock? = null

    // Hardware Step Counter (cumulative since boot) + Step Detector (instant per-step pulse)
    private var sensorManager: SensorManager? = null
    private var stepCounterSensor: Sensor? = null
    private var stepDetectorSensor: Sensor? = null
    private var stepSensorsRegistered = false
    private var latestSensorStepsTotal: Float? = null

    private var pendingHealthPermissionResult: MethodChannel.Result? = null
    private var pendingNotifPermissionResult: MethodChannel.Result? = null

    private val healthPermissions = setOf(
        HealthPermission.getReadPermission(StepsRecord::class),
        HealthPermission.getReadPermission(DistanceRecord::class),
    )

    private lateinit var healthPermissionLauncher: ActivityResultLauncher<Set<String>>

    override fun onCreate(savedInstanceState: android.os.Bundle?) {
        super.onCreate(savedInstanceState)
        healthPermissionLauncher = registerForActivityResult(
            PermissionController.createRequestPermissionResultContract()
        ) { granted ->
            initStepSensorsOnMainThread()
            val ok = granted.contains(HealthPermission.getReadPermission(StepsRecord::class)) ||
                hasActivityRecognitionPermission()
            pendingHealthPermissionResult?.success(ok)
            pendingHealthPermissionResult = null
        }
        MeshDropReminderReceiver.ensureChannels(this)
        initStepSensorsOnMainThread()
    }

    override fun onResume() {
        super.onResume()
        initStepSensorsOnMainThread()
        try {
            sensorManager?.flush(this)
        } catch (_: Exception) {}
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
        platformChannel = channel
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "acquireMulticastLock" -> result.success(acquireMulticastLock())
                "releaseMulticastLock" -> {
                    releaseMulticastLock()
                    result.success(true)
                }
                "getDeviceTelemetry" -> result.success(collectDeviceTelemetry())
                "hasUsageAccess" -> result.success(hasUsageAccessPermission())
                "openUsageAccessSettings" -> {
                    try {
                        val intent = Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS).apply {
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        startActivity(intent)
                        result.success(true)
                    } catch (_: Exception) {
                        result.success(false)
                    }
                }
                "getUsageStats" -> {
                    val days = call.argument<Int>("days") ?: 7
                    scope.launch {
                        val data = withContext(Dispatchers.IO) { collectUsageStats(days) }
                        result.success(data)
                    }
                }
                "getHealthStatus" -> {
                    scope.launch {
                        val data = withContext(Dispatchers.IO) { collectHealthStatus() }
                        result.success(data)
                    }
                }
                "requestHealthPermissions" -> {
                    requestHealthOrActivityPermissions(result)
                }
                "getHealthMetrics" -> {
                    val days = call.argument<Int>("days") ?: 7
                    initStepSensorsOnMainThread()
                    try {
                        sensorManager?.flush(this)
                    } catch (_: Exception) {}
                    scope.launch {
                        val data = withContext(Dispatchers.IO) { collectHealthMetrics(days) }
                        result.success(data)
                    }
                }
                "requestNotificationPermission" -> {
                    requestNotificationPermission(result)
                }
                "scheduleReminder" -> {
                    val id = call.argument<String>("id") ?: ""
                    val title = call.argument<String>("title") ?: "MeshDrop Reminder"
                    val body = call.argument<String>("body") ?: ""
                    val category = call.argument<String>("category") ?: "general"
                    val triggerAtMs = (call.argument<Number>("triggerAtMs"))?.toLong() ?: 0L
                    val quietStart = call.argument<Int>("quietStartHour") ?: -1
                    val quietEnd = call.argument<Int>("quietEndHour") ?: -1
                    if (id.isNotEmpty() && triggerAtMs > 0L) {
                        MeshDropReminderReceiver.scheduleAlarm(
                            this,
                            id,
                            title,
                            body,
                            category,
                            triggerAtMs,
                            quietStart,
                            quietEnd,
                        )
                        result.success(true)
                    } else {
                        result.success(false)
                    }
                }
                "cancelReminder" -> {
                    val id = call.argument<String>("id") ?: ""
                    if (id.isNotEmpty()) {
                        MeshDropReminderReceiver.cancelAlarm(this, id)
                    }
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    // -------------------------------------------------------------------------
    // Multicast Lock
    // -------------------------------------------------------------------------

    private fun acquireMulticastLock(): Boolean {
        return try {
            val wifiManager =
                applicationContext.getSystemService(Context.WIFI_SERVICE) as? WifiManager
                    ?: return false
            if (multicastLock == null) {
                multicastLock = wifiManager.createMulticastLock("meshdrop_multicast_lock").apply {
                    setReferenceCounted(false)
                }
            }
            if (multicastLock?.isHeld == false) {
                multicastLock?.acquire()
            }
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun releaseMulticastLock() {
        try {
            if (multicastLock?.isHeld == true) {
                multicastLock?.release()
            }
        } catch (_: Exception) {}
    }

    // -------------------------------------------------------------------------
    // Phase 4: Real Android Device Telemetry
    // -------------------------------------------------------------------------

    private fun collectDeviceTelemetry(): Map<String, Any?> {
        val batteryIntent = registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
        val level = batteryIntent?.getIntExtra(BatteryManager.EXTRA_LEVEL, -1) ?: -1
        val scale = batteryIntent?.getIntExtra(BatteryManager.EXTRA_SCALE, 100) ?: 100
        val batteryPct = if (level >= 0 && scale > 0) (level * 100) / scale else null
        val statusCode = batteryIntent?.getIntExtra(BatteryManager.EXTRA_STATUS, -1) ?: -1
        val isCharging = statusCode == BatteryManager.BATTERY_STATUS_CHARGING ||
            statusCode == BatteryManager.BATTERY_STATUS_FULL
        val batteryStatus = when (statusCode) {
            BatteryManager.BATTERY_STATUS_CHARGING -> "Charging"
            BatteryManager.BATTERY_STATUS_FULL -> "Full"
            BatteryManager.BATTERY_STATUS_DISCHARGING -> "Discharging"
            BatteryManager.BATTERY_STATUS_NOT_CHARGING -> "Not charging"
            else -> "Unknown"
        }

        val activityManager = getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
        val memInfo = ActivityManager.MemoryInfo()
        activityManager.getMemoryInfo(memInfo)

        val statFs = StatFs(Environment.getDataDirectory().path)
        val totalStorage = statFs.totalBytes
        val availStorage = statFs.availableBytes

        val cm = getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
        val activeNet = cm.activeNetwork
        val caps = if (activeNet != null) cm.getNetworkCapabilities(activeNet) else null
        val networkType = when {
            caps == null -> "Offline"
            caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) -> "Wi-Fi"
            caps.hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET) -> "Ethernet"
            caps.hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR) -> "Cellular"
            else -> "Connected"
        }

        return mapOf(
            "osVersion" to "Android ${Build.VERSION.RELEASE} (${Build.MODEL})",
            "uptimeSeconds" to (SystemClock.elapsedRealtime() / 1000L),
            "totalMemoryBytes" to memInfo.totalMem,
            "availableMemoryBytes" to memInfo.availMem,
            "totalStorageBytes" to totalStorage,
            "availableStorageBytes" to availStorage,
            "batteryPercent" to batteryPct,
            "isCharging" to isCharging,
            "batteryStatus" to batteryStatus,
            "networkType" to networkType,
            "networkName" to null,
        )
    }

    // -------------------------------------------------------------------------
    // Phase 5: Android UsageStatsManager Digital Wellbeing
    // -------------------------------------------------------------------------

    private fun hasUsageAccessPermission(): Boolean {
        val appOps = getSystemService(Context.APP_OPS_SERVICE) as AppOpsManager
        val mode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            appOps.unsafeCheckOpNoThrow(
                AppOpsManager.OPSTR_GET_USAGE_STATS,
                Process.myUid(),
                packageName
            )
        } else {
            @Suppress("DEPRECATION")
            appOps.checkOpNoThrow(
                AppOpsManager.OPSTR_GET_USAGE_STATS,
                Process.myUid(),
                packageName
            )
        }
        return mode == AppOpsManager.MODE_ALLOWED
    }

    private fun collectUsageStats(days: Int): Map<String, Any?> {
        if (!hasUsageAccessPermission()) {
            return mapOf(
                "permissionGranted" to false,
                "source" to "android_usage_stats",
                "todayScreenTimeSeconds" to 0,
                "unlockCount" to 0,
                "topApps" to emptyList<Map<String, Any?>>(),
                "weeklyTotals" to emptyList<Map<String, Any?>>(),
                "todayIntervals" to emptyList<Map<String, Any?>>(),
            )
        }

        val usm = getSystemService(Context.USAGE_STATS_SERVICE) as UsageStatsManager
        val pm = packageManager
        val now = System.currentTimeMillis()
        val cal = Calendar.getInstance().apply {
            set(Calendar.HOUR_OF_DAY, 0)
            set(Calendar.MINUTE, 0)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
        }
        val startOfToday = cal.timeInMillis

        val events = usm.queryEvents(startOfToday, now)
        val event = UsageEvents.Event()
        val activeStartByPkg = mutableMapOf<String, Long>()
        val durationMsByPkg = mutableMapOf<String, Long>()
        val todayIntervals = mutableListOf<Map<String, Any>>()
        var unlockCount = 0

        while (events.hasNextEvent()) {
            events.getNextEvent(event)
            val pkg = event.packageName ?: continue
            when (event.eventType) {
                UsageEvents.Event.ACTIVITY_RESUMED,
                @Suppress("DEPRECATION")
                UsageEvents.Event.MOVE_TO_FOREGROUND -> {
                    activeStartByPkg[pkg] = event.timeStamp
                }
                UsageEvents.Event.ACTIVITY_PAUSED,
                UsageEvents.Event.ACTIVITY_STOPPED,
                @Suppress("DEPRECATION")
                UsageEvents.Event.MOVE_TO_BACKGROUND -> {
                    val started = activeStartByPkg.remove(pkg)
                    if (started != null && event.timeStamp > started) {
                        val delta = event.timeStamp - started
                        durationMsByPkg[pkg] = (durationMsByPkg[pkg] ?: 0L) + delta
                        if (delta >= 1000L) {
                            todayIntervals.add(mapOf("startMs" to started, "endMs" to event.timeStamp))
                        }
                    }
                }
                UsageEvents.Event.KEYGUARD_HIDDEN -> {
                    unlockCount++
                }
            }
        }
        for ((pkg, started) in activeStartByPkg) {
            if (now > started) {
                val delta = now - started
                durationMsByPkg[pkg] = (durationMsByPkg[pkg] ?: 0L) + delta
                todayIntervals.add(mapOf("startMs" to started, "endMs" to now))
            }
        }

        val todayTotalSec = (durationMsByPkg.values.sum() / 1000L).toInt()
        val topApps = durationMsByPkg.entries
            .filter { it.value >= 1000L }
            .sortedByDescending { it.value }
            .take(15)
            .map { (pkg, ms) ->
                val appLabel = try {
                    val info = pm.getApplicationInfo(pkg, 0)
                    pm.getApplicationLabel(info).toString()
                } catch (_: Exception) {
                    pkg.substringAfterLast('.')
                }
                mapOf(
                    "packageName" to pkg,
                    "displayName" to appLabel,
                    "durationSeconds" to (ms / 1000L).toInt(),
                )
            }

        val dateFmt = SimpleDateFormat("yyyy-MM-dd", Locale.US)
        val weeklyTotals = mutableListOf<Map<String, Any>>()
        for (offset in (days - 1) downTo 0) {
            val dayStart = Calendar.getInstance().apply {
                add(Calendar.DAY_OF_YEAR, -offset)
                set(Calendar.HOUR_OF_DAY, 0)
                set(Calendar.MINUTE, 0)
                set(Calendar.SECOND, 0)
                set(Calendar.MILLISECOND, 0)
            }.timeInMillis
            val dayEnd = if (offset == 0) now else dayStart + 86_400_000L - 1
            val dateIso = dateFmt.format(Date(dayStart))

            val daySeconds = if (offset == 0) {
                todayTotalSec
            } else {
                val stats = usm.queryUsageStats(UsageStatsManager.INTERVAL_DAILY, dayStart, dayEnd)
                val sumMs = stats?.sumOf { it.totalTimeInForeground } ?: 0L
                (sumMs / 1000L).toInt()
            }
            weeklyTotals.add(
                mapOf(
                    "dateIso" to dateIso,
                    "totalSeconds" to daySeconds,
                    "unlockCount" to if (offset == 0) unlockCount else 0,
                )
            )
        }

        return mapOf(
            "permissionGranted" to true,
            "source" to "android_usage_stats",
            "todayScreenTimeSeconds" to todayTotalSec,
            "unlockCount" to unlockCount,
            "topApps" to topApps,
            "weeklyTotals" to weeklyTotals,
            "todayIntervals" to todayIntervals,
        )
    }

    // -------------------------------------------------------------------------
    // Phase 5: Live Real-Time Hardware Step Detector + Step Counter + Health Connect
    // -------------------------------------------------------------------------

    private fun hasActivityRecognitionPermission(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            ContextCompat.checkSelfPermission(
                this,
                Manifest.permission.ACTIVITY_RECOGNITION
            ) == PackageManager.PERMISSION_GRANTED
        } else {
            true
        }
    }

    private fun todayDateIso(): String =
        SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())

    private fun initStepSensorsOnMainThread() {
        mainHandler.post {
            if (!hasActivityRecognitionPermission() || stepSensorsRegistered) return@post
            try {
                sensorManager = getSystemService(Context.SENSOR_SERVICE) as? SensorManager
                stepCounterSensor = sensorManager?.getDefaultSensor(Sensor.TYPE_STEP_COUNTER)
                stepDetectorSensor = sensorManager?.getDefaultSensor(Sensor.TYPE_STEP_DETECTOR)
                var registeredAny = false
                // maxReportLatencyUs = 0 guarantees immediate delivery (no hardware batch lag!)
                stepCounterSensor?.let {
                    if (sensorManager?.registerListener(this, it, SensorManager.SENSOR_DELAY_UI, 0) == true) {
                        registeredAny = true
                    }
                }
                stepDetectorSensor?.let {
                    if (sensorManager?.registerListener(this, it, SensorManager.SENSOR_DELAY_FASTEST, 0) == true) {
                        registeredAny = true
                    }
                }
                stepSensorsRegistered = registeredAny
            } catch (_: Exception) {}
        }
    }

    override fun onSensorChanged(event: SensorEvent?) {
        if (event == null || event.values.isEmpty()) return
        val prefs = getSharedPreferences("meshdrop_steps", Context.MODE_PRIVATE)
        val today = todayDateIso()
        val savedDate = prefs.getString("today_date", null)
        if (savedDate != today) {
            prefs.edit()
                .putString("today_date", today)
                .putInt("today_steps_$today", 0)
                .putFloat("baseline_steps", -1f)
                .apply()
        }

        var currentTodaySteps = prefs.getInt("today_steps_$today", 0)

        when (event.sensor.type) {
            Sensor.TYPE_STEP_DETECTOR -> {
                // Instant hardware footstep pulse: increments immediately while walking!
                currentTodaySteps += 1
                prefs.edit().putInt("today_steps_$today", currentTodaySteps).apply()
            }
            Sensor.TYPE_STEP_COUNTER -> {
                // Cumulative hardware count since boot: captures steps taken while app was paused!
                val totalSinceBoot = event.values[0]
                latestSensorStepsTotal = totalSinceBoot
                val baseline = prefs.getFloat("baseline_steps", -1f)
                if (baseline < 0f || totalSinceBoot < baseline) {
                    // Preserve any detected steps already counted today as offset
                    val adjustedBaseline = (totalSinceBoot - currentTodaySteps).coerceAtLeast(0f)
                    prefs.edit()
                        .putFloat("baseline_steps", adjustedBaseline)
                        .putFloat("latest_steps", totalSinceBoot)
                        .apply()
                } else {
                    val delta = (totalSinceBoot - baseline).toInt().coerceAtLeast(0)
                    if (delta > currentTodaySteps) {
                        currentTodaySteps = delta
                    }
                    prefs.edit()
                        .putFloat("latest_steps", totalSinceBoot)
                        .putInt("today_steps_$today", currentTodaySteps)
                        .apply()
                }
            }
            else -> return
        }

        // Push real-time step update straight to Flutter UI without waiting for 20s poll!
        val pushedSteps = currentTodaySteps
        mainHandler.post {
            try {
                platformChannel?.invokeMethod(
                    "onStepUpdate",
                    mapOf(
                        "todaySteps" to pushedSteps,
                        "todayDistanceMeters" to (pushedSteps * 0.75),
                        "dateIso" to today,
                    )
                )
            } catch (_: Exception) {}
        }
    }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {}

    private fun readSensorTodaySteps(): Int {
        val prefs = getSharedPreferences("meshdrop_steps", Context.MODE_PRIVATE)
        val today = todayDateIso()
        val stored = prefs.getInt("today_steps_$today", 0)
        val baseline = prefs.getFloat("baseline_steps", -1f)
        val latest = latestSensorStepsTotal ?: prefs.getFloat("latest_steps", -1f)
        val counterDelta = if (prefs.getString("today_date", null) == today && baseline >= 0f && latest >= baseline) {
            (latest - baseline).toInt()
        } else {
            0
        }
        return maxOf(stored, counterDelta)
    }

    private fun readSensorWeeklyHistory(days: Int): List<Map<String, Any>> {
        val prefs = getSharedPreferences("meshdrop_steps", Context.MODE_PRIVATE)
        val dateFmt = SimpleDateFormat("yyyy-MM-dd", Locale.US)
        val out = mutableListOf<Map<String, Any>>()
        for (offset in (days - 1) downTo 0) {
            val cal = Calendar.getInstance().apply { add(Calendar.DAY_OF_YEAR, -offset) }
            val iso = dateFmt.format(cal.time)
            val steps = if (offset == 0) readSensorTodaySteps() else prefs.getInt("today_steps_$iso", 0)
            out.add(
                mapOf(
                    "dateIso" to iso,
                    "steps" to steps,
                    "distanceMeters" to (steps * 0.75),
                )
            )
        }
        return out
    }

    private suspend fun collectHealthStatus(): Map<String, Any> {
        val sdkStatus = try {
            HealthConnectClient.getSdkStatus(this)
        } catch (_: Exception) {
            HealthConnectClient.SDK_UNAVAILABLE
        }
        val hcAvailable = sdkStatus == HealthConnectClient.SDK_AVAILABLE
        var hcGranted = false
        if (hcAvailable) {
            hcGranted = try {
                val client = HealthConnectClient.getOrCreate(this)
                val granted = client.permissionController.getGrantedPermissions()
                granted.contains(HealthPermission.getReadPermission(StepsRecord::class))
            } catch (_: Exception) {
                false
            }
        }
        val sm = getSystemService(Context.SENSOR_SERVICE) as? SensorManager
        val hasStepSensor = sm?.getDefaultSensor(Sensor.TYPE_STEP_COUNTER) != null ||
            sm?.getDefaultSensor(Sensor.TYPE_STEP_DETECTOR) != null
        val activityGranted = hasActivityRecognitionPermission()

        return mapOf(
            "healthConnectAvailable" to hcAvailable,
            "healthConnectGranted" to hcGranted,
            "stepSensorAvailable" to hasStepSensor,
            "activityRecognitionGranted" to activityGranted,
        )
    }

    private fun launchHealthConnectOrFinish() {
        val sdkStatus = try {
            HealthConnectClient.getSdkStatus(this)
        } catch (_: Exception) {
            HealthConnectClient.SDK_UNAVAILABLE
        }
        if (sdkStatus == HealthConnectClient.SDK_AVAILABLE) {
            try {
                healthPermissionLauncher.launch(healthPermissions)
                return
            } catch (_: Exception) {}
        }
        pendingHealthPermissionResult?.success(hasActivityRecognitionPermission())
        pendingHealthPermissionResult = null
    }

    private fun requestHealthOrActivityPermissions(result: MethodChannel.Result) {
        pendingHealthPermissionResult = result
        // Sequential flow: first request ACTIVITY_RECOGNITION, THEN launch Health Connect
        // in onRequestPermissionsResult so Android never drops one dialog!
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q && !hasActivityRecognitionPermission()) {
            ActivityCompat.requestPermissions(
                this,
                arrayOf(Manifest.permission.ACTIVITY_RECOGNITION),
                9101
            )
            return
        }
        initStepSensorsOnMainThread()
        launchHealthConnectOrFinish()
    }

    private fun requestNotificationPermission(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            val granted = ContextCompat.checkSelfPermission(
                this,
                Manifest.permission.POST_NOTIFICATIONS
            ) == PackageManager.PERMISSION_GRANTED
            if (!granted) {
                pendingNotifPermissionResult = result
                ActivityCompat.requestPermissions(
                    this,
                    arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                    9102
                )
                return
            }
        }
        result.success(true)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == 9101) {
            if (grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED) {
                initStepSensorsOnMainThread()
            }
            launchHealthConnectOrFinish()
        } else if (requestCode == 9102) {
            val ok = grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED
            pendingNotifPermissionResult?.success(ok)
            pendingNotifPermissionResult = null
        }
    }

    private suspend fun collectHealthMetrics(days: Int): Map<String, Any?> {
        val status = collectHealthStatus()
        val hcAvailable = status["healthConnectAvailable"] as Boolean
        val hcGranted = status["healthConnectGranted"] as Boolean
        val activityGranted = status["activityRecognitionGranted"] as Boolean
        val sensorTodaySteps = if (activityGranted) readSensorTodaySteps() else 0

        if (hcAvailable && hcGranted) {
            try {
                val client = HealthConnectClient.getOrCreate(this)
                val zone = ZoneId.systemDefault()
                val today = LocalDate.now(zone)
                val weekly = mutableListOf<Map<String, Any?>>()
                var todaySteps = 0
                var todayDist: Double? = null

                for (offset in (days - 1) downTo 0) {
                    val date = today.minusDays(offset.toLong())
                    val start: Instant = date.atStartOfDay(zone).toInstant()
                    val end: Instant = if (offset == 0) {
                        Instant.now()
                    } else {
                        date.plusDays(1).atStartOfDay(zone).toInstant()
                    }
                    val agg = client.aggregate(
                        AggregateRequest(
                            metrics = setOf(
                                StepsRecord.COUNT_TOTAL,
                                DistanceRecord.DISTANCE_TOTAL
                            ),
                            timeRangeFilter = TimeRangeFilter.between(start, end)
                        )
                    )
                    var steps = (agg[StepsRecord.COUNT_TOTAL] ?: 0L).toInt()
                    var distMeters = agg[DistanceRecord.DISTANCE_TOTAL]?.inMeters
                    if (offset == 0) {
                        if (sensorTodaySteps > steps) {
                            steps = sensorTodaySteps
                            if (distMeters == null || distMeters <= 0.0) {
                                distMeters = steps * 0.75
                            }
                        }
                        todaySteps = steps
                        todayDist = distMeters
                    }
                    weekly.add(
                        mapOf(
                            "dateIso" to date.toString(),
                            "steps" to steps,
                            "distanceMeters" to distMeters,
                        )
                    )
                }

                val effectiveSource = if (sensorTodaySteps > 0 && todaySteps == sensorTodaySteps) {
                    "step_counter_sensor"
                } else {
                    "health_connect"
                }

                return mapOf(
                    "source" to effectiveSource,
                    "healthConnectAvailable" to true,
                    "permissionGranted" to true,
                    "todaySteps" to todaySteps,
                    "todayDistanceMeters" to todayDist,
                    "weeklySteps" to weekly,
                )
            } catch (_: Exception) {
                // Fall through to step counter sensor fallback.
            }
        }

        if (activityGranted) {
            initStepSensorsOnMainThread()
            val weekly = readSensorWeeklyHistory(days)
            return mapOf(
                "source" to "step_counter_sensor",
                "healthConnectAvailable" to hcAvailable,
                "permissionGranted" to true,
                "todaySteps" to sensorTodaySteps,
                "todayDistanceMeters" to (sensorTodaySteps * 0.75),
                "weeklySteps" to weekly,
            )
        }

        return mapOf(
            "source" to "unavailable",
            "healthConnectAvailable" to hcAvailable,
            "permissionGranted" to false,
            "todaySteps" to 0,
            "todayDistanceMeters" to null,
            "weeklySteps" to emptyList<Map<String, Any?>>(),
        )
    }

    override fun onDestroy() {
        releaseMulticastLock()
        try {
            sensorManager?.unregisterListener(this)
            stepSensorsRegistered = false
        } catch (_: Exception) {}
        scope.cancel()
        super.onDestroy()
    }
}
