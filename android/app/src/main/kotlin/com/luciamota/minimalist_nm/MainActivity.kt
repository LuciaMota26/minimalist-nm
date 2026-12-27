package com.luciamota.minimalist_nm

import android.app.Activity
import android.os.Bundle
import android.widget.TextView
import androidx.health.connect.client.HealthConnectClient
import androidx.health.connect.client.PermissionController
import androidx.health.connect.client.permission.HealthPermission
import androidx.health.connect.client.records.*
import androidx.health.connect.client.records.ExerciseSessionRecord as Exercise
import androidx.health.connect.client.request.*
import androidx.health.connect.client.time.TimeRangeFilter
import androidx.lifecycle.lifecycleScope
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.launch
import java.time.*

class HealthInfoActivity : Activity() {
    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        setContentView(TextView(this).apply {
            setPadding(48, 96, 48, 48)
            textSize = 18f
            text = "Health Connect\n\nNutriMate reads steps, workouts, distance and active energy to show activity and estimate calories. Daily step totals, hourly counts and supported sessions are stored in your private Firebase diary. No data is written to Health Connect. Revoke access in Health Connect at any time. Previously saved data remains in your diary."
        })
    }
}

class MainActivity : FlutterFragmentActivity() {
    private val reminderChannel = ReminderChannel(this)
    private val steps = HealthPermission.getReadPermission(StepsRecord::class)
    private val exercise = HealthPermission.getReadPermission(Exercise::class)
    private val energy = HealthPermission.getReadPermission(ActiveCaloriesBurnedRecord::class)
    private val distance = HealthPermission.getReadPermission(DistanceRecord::class)
    private val permissions = setOf(steps, exercise, energy, distance)
    private var waiting: MethodChannel.Result? = null
    private val request = registerForActivityResult(
        PermissionController.createRequestPermissionResultContract()
    ) {
        waiting?.success(null)
        waiting = null
    }

    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        reminderChannel.bind(MethodChannel(engine.dartExecutor.binaryMessenger, "onyx/reminders"))
        MethodChannel(engine.dartExecutor.binaryMessenger, "onyx/health").setMethodCallHandler { call, result ->
            if (HealthConnectClient.getSdkStatus(this) != HealthConnectClient.SDK_AVAILABLE) {
                result.success(mapOf("state" to "unavailable"))
            } else if (call.method == "request") {
                if (waiting != null) {
                    result.error("busy", "Request in progress", null)
                } else {
                    waiting = result
                    try { request.launch(permissions) } catch (e: Exception) {
                        waiting = null
                        result.error("permission", "Could not request access", null)
                    }
                }
            } else if (call.method == "read") {
                lifecycleScope.launch {
                    try {
                        result.success(readDay(
                            LocalDate.parse(call.argument<String>("day")),
                            call.argument<List<Map<String, Any>>>("manual") ?: emptyList()
                        ))
                    } catch (e: Exception) {
                        result.error("health", e.javaClass.simpleName, null)
                    }
                }
            } else result.notImplemented()
        }
    }

    private fun sport(r: Exercise): String? = when (r.exerciseType) {
        Exercise.EXERCISE_TYPE_WALKING -> "walking"
        Exercise.EXERCISE_TYPE_RUNNING, Exercise.EXERCISE_TYPE_RUNNING_TREADMILL -> "running"
        Exercise.EXERCISE_TYPE_BIKING -> "cycling"
        Exercise.EXERCISE_TYPE_BIKING_STATIONARY -> "spinning"
        Exercise.EXERCISE_TYPE_SWIMMING_OPEN_WATER, Exercise.EXERCISE_TYPE_SWIMMING_POOL -> "swimming"
        Exercise.EXERCISE_TYPE_YOGA -> "yoga"
        else -> {
            val label = r.title.orEmpty().lowercase()
            when {
                "crossfit" in label || "cross fit" in label -> "crossFit"
                "jump rope" in label || "skipping rope" in label || "comba" in label -> "jumpRope"
                r.exerciseType == Exercise.EXERCISE_TYPE_HIGH_INTENSITY_INTERVAL_TRAINING -> "hiit"
                r.exerciseType == Exercise.EXERCISE_TYPE_STRENGTH_TRAINING ||
                    r.exerciseType == Exercise.EXERCISE_TYPE_WEIGHTLIFTING -> "strengthTraining"
                else -> null
            }
        }
    }

    private suspend fun readDay(day: LocalDate, manual: List<Map<String, Any>>): Map<String, Any> {
        val client = HealthConnectClient.getOrCreate(this)
        val granted = client.permissionController.getGrantedPermissions()
        val state = when {
            granted.containsAll(permissions) -> "connected"
            granted.intersect(permissions).isEmpty() -> "denied"
            else -> "partial"
        }
        val out = mutableMapOf<String, Any>("state" to state)
        out["missing"] = mapOf(steps to "Steps", exercise to "Workouts", energy to "Active energy", distance to "Distance").filterKeys { it !in granted }.values.toList()
        val zone = ZoneId.systemDefault()
        val from = day.atStartOfDay(zone).toInstant()
        val until = day.plusDays(1).atStartOfDay(zone).toInstant()
        val range = TimeRangeFilter.between(from, until)
        if (steps in granted) {
            val metric = StepsRecord.COUNT_TOTAL
            val hours = MutableList(24) { 0L }
            val total = client.aggregate(AggregateRequest(setOf(metric), range))[metric]
            if (total != null) {
                for (bucket in client.aggregateGroupByDuration(
                    AggregateGroupByDurationRequest(setOf(metric), range, Duration.ofHours(1))
                )) {
                    val hour = bucket.startTime.atZone(zone).hour
                    hours[hour] = hours[hour] + (bucket.result[metric] ?: 0L)
                }
                out["steps"] = total
                out["hours"] = hours
            } else out["emptySteps"] = true
        }
        suspend fun active(a: Instant, b: Instant): Double? {
            if (energy !in granted) return null
            val metric = ActiveCaloriesBurnedRecord.ACTIVE_CALORIES_TOTAL
            return client.aggregate(AggregateRequest(setOf(metric), TimeRangeFilter.between(a,b)))[metric]?.inKilocalories
        }
        if (energy in granted) {
            val matches = mutableMapOf<String, Double>()
            for (m in manual) {
                val a = Instant.ofEpochMilli((m["start"] as Number).toLong())
                val b = Instant.ofEpochMilli((m["end"] as Number).toLong())
                active(a,b)?.let { matches[m["id"] as String] = it }
            }
            out["matches"] = matches
        }
        if (exercise in granted) {
            val rows = mutableListOf<Map<String, Any?>>()
            var token: String? = null
            do {
                val page = client.readRecords(ReadRecordsRequest(
                    Exercise::class, TimeRangeFilter.between(from.minus(Duration.ofDays(1)), until),
                    pageToken = token
                ))
                for (r in page.records) {
                    val type = sport(r) ?: continue
                    val a = maxOf(from, r.startTime)
                    val b = minOf(until, r.endTime)
                    if (a >= b) continue
                    val km = if (distance in granted && type in setOf("walking","running","cycling","swimming")) {
                        val metric = DistanceRecord.DISTANCE_TOTAL
                        client.aggregate(AggregateRequest(setOf(metric), TimeRangeFilter.between(a,b)))[metric]?.inKilometers
                    } else null
                    rows.add(mapOf(
                        "id" to (r.metadata.dataOrigin.packageName + ":" + r.metadata.id),
                        "sport" to type, "start" to a.toEpochMilli(), "end" to b.toEpochMilli(),
                        "endOffset" to b.minusMillis(1).atZone(zone).offset.totalSeconds / 60,
                        "offset" to a.atZone(zone).offset.totalSeconds / 60,
                        "km" to km?.takeIf { it > 0 },
                        "kcal" to if (type == "spinning" || type == "jumpRope") active(a,b) else null
                    ))
                }
                token = page.pageToken
            } while (token != null)
            out["rows"] = rows
        }
        return out
    }
}
