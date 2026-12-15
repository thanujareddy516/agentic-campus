package com.example.flutter_agentic_ai_clg_managment

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothGatt
import android.bluetooth.BluetoothGattCallback
import android.bluetooth.BluetoothGattCharacteristic
import android.bluetooth.BluetoothGattServer
import android.bluetooth.BluetoothGattServerCallback
import android.bluetooth.BluetoothGattService
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothProfile
import android.bluetooth.BluetoothAdapter
import android.bluetooth.le.AdvertiseCallback
import android.bluetooth.le.AdvertiseData
import android.bluetooth.le.AdvertiseSettings
import android.bluetooth.le.ScanCallback
import android.bluetooth.le.ScanFilter
import android.bluetooth.le.ScanResult
import android.bluetooth.le.ScanSettings
import android.content.pm.PackageManager
import android.content.Intent
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.ParcelUuid
import android.os.SystemClock
import android.util.Log
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.UUID

/**
 * BLE lab radio layer (Android). Dart (lib/ble_token.dart) builds the token UUID and payload; this class
 * only advertises, serves the GATT read, and writes the check-in to the teacher.
 * Same channel API as the iOS BleLab in ios/Runner/AppDelegate.swift. UUIDs match tools/ble_lab/common.py.
 * shortcut: no foreground service, so it only runs while the app is open; add a connectedDevice FGS for real use.
 */
@SuppressLint("MissingPermission") // every radio call goes through withPerms()
class BleLab(private val activity: Activity, private val channel: MethodChannel) :
    MethodChannel.MethodCallHandler {

    companion object {
        val PHONE_SVC: UUID = UUID.fromString("a71c5e00-0000-4000-8000-00805f9b34fb")
        val TOKEN_CHAR: UUID = UUID.fromString("a71c5e01-0000-4000-8000-00805f9b34fb")
        val TEACHER_SVC: UUID = UUID.fromString("a71c5e10-0000-4000-8000-00805f9b34fb")
        val CHECKIN_CHAR: UUID = UUID.fromString("a71c5e11-0000-4000-8000-00805f9b34fb")
        const val PERM_REQUEST = 4711
        const val ENABLE_REQUEST = 4712
    }

    private val manager = activity.getSystemService(BluetoothManager::class.java)
    private val main = Handler(Looper.getMainLooper())
    private var gattServer: BluetoothGattServer? = null
    private var readValue = ByteArray(0)
    private var checkInPayload = ByteArray(0)
    private var checkInStart = 0L
    private var gatt: BluetoothGatt? = null
    private val pendingActions = mutableListOf<() -> Unit>()
    private var permissionRequestInFlight = false
    private var pendingReadyResult: MethodChannel.Result? = null

    init {
        channel.setMethodCallHandler(this)
    }

    private fun ByteArray.hex() = joinToString("") { "%02x".format(it) }

    private fun elapsed() = "%.1f".format((SystemClock.elapsedRealtime() - checkInStart) / 1000.0)

    private fun log(s: String) {
        val line = "${SimpleDateFormat("HH:mm:ss", Locale.US).format(Date())} [android] $s"
        Log.i("BLELAB", line) // also visible with `adb logcat -s BLELAB`
        main.post { channel.invokeMethod("log", line) }
    }

    // --- permissions: Android 12+ "Nearby devices"; Android 11 and older need location to scan ---

    private fun neededPerms(): Array<String> =
        if (Build.VERSION.SDK_INT >= 31) arrayOf(
            Manifest.permission.BLUETOOTH_ADVERTISE,
            Manifest.permission.BLUETOOTH_SCAN,
            Manifest.permission.BLUETOOTH_CONNECT,
        ) else arrayOf(Manifest.permission.ACCESS_FINE_LOCATION)

    private fun withPerms(action: () -> Unit) {
    val missing = neededPerms().filter {
        activity.checkSelfPermission(it) != PackageManager.PERMISSION_GRANTED
    }

    if (missing.isEmpty()) {
        action()
        return
    }

    pendingActions.add(action)
    if (!permissionRequestInFlight) {
        permissionRequestInFlight = true
        activity.requestPermissions(missing.toTypedArray(), PERM_REQUEST)
    }
}

    fun onPermissionsResult(requestCode: Int, results: IntArray) {
    if (requestCode != PERM_REQUEST) return

    permissionRequestInFlight = false
    val actions = pendingActions.toList()
    pendingActions.clear()

    if (results.isNotEmpty() &&
        results.all { it == PackageManager.PERMISSION_GRANTED }) {
        actions.forEach { it() }
    } else {
        pendingReadyResult?.success(false)
        pendingReadyResult = null
        log("Bluetooth permission denied")
    }
}

    fun onActivityResult(requestCode: Int, resultCode: Int) {
        if (requestCode != ENABLE_REQUEST) return
        val readyResult = pendingReadyResult ?: return
        pendingReadyResult = null
        readyResult.success(
            resultCode == Activity.RESULT_OK && manager.adapter?.isEnabled == true
        )
    }

    private fun ensureBluetoothReady(result: MethodChannel.Result) {
        if (pendingReadyResult != null) {
            result.error("busy", "Bluetooth request already in progress", null)
            return
        }
        pendingReadyResult = result
        withPerms {
            val adapter = manager.adapter
            if (adapter == null) {
                pendingReadyResult = null
                result.error("unsupported", "This phone does not support Bluetooth", null)
            } else if (adapter.isEnabled) {
                pendingReadyResult = null
                result.success(true)
            } else {
                try {
                    activity.startActivityForResult(
                        Intent(BluetoothAdapter.ACTION_REQUEST_ENABLE), ENABLE_REQUEST
                    )
                } catch (error: Exception) {
                    pendingReadyResult = null
                    result.error("unavailable", "Could not open Bluetooth prompt", error.message)
                }
            }
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "ensureBluetoothReady" -> ensureBluetoothReady(result)
            "startPeripheral" -> {
                val tokenUuid = call.argument<String>("tokenUuid")
                val fixedSvc = call.argument<Boolean>("fixedSvc") ?: true
                readValue = call.argument<ByteArray>("readValue") ?: ByteArray(0)
                withPerms { startPeripheral(tokenUuid, fixedSvc) }
                result.success(null)
            }
            "checkInToTeacher" -> {
                checkInPayload = call.argument<ByteArray>("payload") ?: ByteArray(0)
                withPerms { scanForTeacher() }
                result.success(null)
            }
            "stopCheckIn" -> {
                if (neededPerms().all { activity.checkSelfPermission(it) == PackageManager.PERMISSION_GRANTED }) {
                    manager.adapter?.bluetoothLeScanner?.stopScan(scanCallback)
                    gatt?.disconnect()
                }
                result.success(null)
            }
            "startTeacherServer" -> {
                withPerms { startTeacherServer() }
                result.success(null)
            }
            "startRollScan" -> {
                withPerms { startRollScan() }
                result.success(null)
            }
            "stop" -> {
                stop()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    // --- peripheral: advertise the token UUID and serve VER|TOKEN over GATT ---

    private val advCallback = object : AdvertiseCallback() {
        override fun onStartSuccess(settings: AdvertiseSettings) = log("advertising started")
        override fun onStartFailure(errorCode: Int) = log("advertise failed code=$errorCode")
    }

    private val serverCallback = object : BluetoothGattServerCallback() {
        override fun onServiceAdded(status: Int, service: BluetoothGattService) =
            log("GATT service added status=$status")

        override fun onCharacteristicReadRequest(
            device: BluetoothDevice, requestId: Int, offset: Int, ch: BluetoothGattCharacteristic,
        ) {
            val ok = offset <= readValue.size
            val value = if (ok) readValue.copyOfRange(offset, readValue.size) else ByteArray(0)
            gattServer?.sendResponse(
                device, requestId,
                if (ok) BluetoothGatt.GATT_SUCCESS else BluetoothGatt.GATT_INVALID_OFFSET,
                offset, value,
            )
            log("GATT READ by ${device.address} -> ${readValue.hex()}")
        }

        // Teacher: a student wrote its check-in (0x20 | roll) to CHECKIN_CHAR.
        override fun onCharacteristicWriteRequest(
            device: BluetoothDevice, requestId: Int, ch: BluetoothGattCharacteristic,
            preparedWrite: Boolean, responseNeeded: Boolean, offset: Int, value: ByteArray?,
        ) {
            val ok = ch.uuid == CHECKIN_CHAR && !preparedWrite && offset == 0 && value != null
            if (responseNeeded) {
                gattServer?.sendResponse(
                    device, requestId,
                    if (ok) BluetoothGatt.GATT_SUCCESS else BluetoothGatt.GATT_REQUEST_NOT_SUPPORTED,
                    offset, null,
                )
            }
            if (!ok) return log("rejected write from ${device.address}")
            log("CHECK-IN from ${device.address} ${value!!.hex()}")
            main.post { channel.invokeMethod("checkIn", mapOf("payload" to value, "from" to device.address)) }
        }
    }

    private fun startPeripheral(tokenUuid: String?, fixedSvc: Boolean) {
        val adapter = manager.adapter ?: return log("no Bluetooth adapter")
        if (!adapter.isEnabled) return log("Bluetooth is off")
        val advertiser = adapter.bluetoothLeAdvertiser ?: return log("advertising not supported")
        if (gattServer == null) {
            gattServer = manager.openGattServer(activity, serverCallback)
            val svc = BluetoothGattService(PHONE_SVC, BluetoothGattService.SERVICE_TYPE_PRIMARY)
            svc.addCharacteristic(
                BluetoothGattCharacteristic(
                    TOKEN_CHAR,
                    BluetoothGattCharacteristic.PROPERTY_READ,
                    BluetoothGattCharacteristic.PERMISSION_READ,
                ),
            )
            gattServer?.addService(svc)
        }
        // Flags(3) + one 128-bit UUID(18) = 21/31 B; a second 128-bit UUID won't fit, so it goes in the scan response.
        val adv = AdvertiseData.Builder().setIncludeDeviceName(false)
        val scanRsp = AdvertiseData.Builder().setIncludeDeviceName(false)
        tokenUuid?.let { adv.addServiceUuid(ParcelUuid.fromString(it)) }
        if (fixedSvc) (if (tokenUuid != null) scanRsp else adv).addServiceUuid(ParcelUuid(PHONE_SVC))
        val settings = AdvertiseSettings.Builder()
            .setAdvertiseMode(AdvertiseSettings.ADVERTISE_MODE_LOW_LATENCY)
            .setTxPowerLevel(AdvertiseSettings.ADVERTISE_TX_POWER_HIGH)
            .setConnectable(true)
            .build()
        advertiser.stopAdvertising(advCallback)
        advertiser.startAdvertising(settings, adv.build(), scanRsp.build(), advCallback)
        log("advertise token=$tokenUuid fixedSvc=$fixedSvc")
    }

    // --- teacher: host the check-in GATT service and advertise it so student phones can find it ---

    private fun startTeacherServer() {
        val adapter = manager.adapter ?: return log("no Bluetooth adapter")
        if (!adapter.isEnabled) return log("Bluetooth is off")
        val advertiser = adapter.bluetoothLeAdvertiser ?: return log("advertising not supported")
        if (gattServer == null) gattServer = manager.openGattServer(activity, serverCallback)
        if (gattServer?.getService(TEACHER_SVC) == null) {
            val svc = BluetoothGattService(TEACHER_SVC, BluetoothGattService.SERVICE_TYPE_PRIMARY)
            svc.addCharacteristic(
                BluetoothGattCharacteristic(
                    CHECKIN_CHAR,
                    BluetoothGattCharacteristic.PROPERTY_WRITE,
                    BluetoothGattCharacteristic.PERMISSION_WRITE,
                ),
            )
            gattServer?.addService(svc)
        }
        val adv = AdvertiseData.Builder().setIncludeDeviceName(false).addServiceUuid(ParcelUuid(TEACHER_SVC)).build()
        val settings = AdvertiseSettings.Builder()
            .setAdvertiseMode(AdvertiseSettings.ADVERTISE_MODE_LOW_LATENCY)
            .setTxPowerLevel(AdvertiseSettings.ADVERTISE_TX_POWER_HIGH)
            .setConnectable(true)
            .build()
        advertiser.stopAdvertising(advCallback)
        advertiser.startAdvertising(settings, adv, null, advCallback)
        log("teacher server advertising $TEACHER_SVC")
    }

    // --- central: find the teacher server and write VER|TOKEN to it ---

    private val scanCallback = object : ScanCallback() {
        override fun onScanResult(callbackType: Int, r: ScanResult) {
            manager.adapter?.bluetoothLeScanner?.stopScan(this)
            if (gatt != null) return // already connecting from an earlier result
            log("found teacher ${r.device.address} rssi=${r.rssi} after ${elapsed()}s")
            gatt = r.device.connectGatt(activity, false, gattCallback, BluetoothDevice.TRANSPORT_LE)
        }

        override fun onScanFailed(errorCode: Int) = log("scan failed code=$errorCode")
    }

    private val gattCallback = object : BluetoothGattCallback() {
        override fun onConnectionStateChange(g: BluetoothGatt, status: Int, newState: Int) {
            when (newState) {
                BluetoothProfile.STATE_CONNECTED -> {
                    log("connected")
                    g.discoverServices()
                }
                BluetoothProfile.STATE_DISCONNECTED -> {
                    log("disconnected status=$status")
                    g.close()
                    if (gatt == g) gatt = null
                }
            }
        }

        override fun onServicesDiscovered(g: BluetoothGatt, status: Int) {
            val ch = g.getService(TEACHER_SVC)?.getCharacteristic(CHECKIN_CHAR)
            if (ch == null) {
                log("check-in characteristic missing")
                g.disconnect()
                return
            }
            if (Build.VERSION.SDK_INT >= 33) {
                g.writeCharacteristic(ch, checkInPayload, BluetoothGattCharacteristic.WRITE_TYPE_DEFAULT)
            } else {
                @Suppress("DEPRECATION")
                ch.value = checkInPayload
                ch.writeType = BluetoothGattCharacteristic.WRITE_TYPE_DEFAULT
                @Suppress("DEPRECATION")
                g.writeCharacteristic(ch)
            }
        }

        override fun onCharacteristicWrite(g: BluetoothGatt, ch: BluetoothGattCharacteristic, status: Int) {
            log(
                if (status == BluetoothGatt.GATT_SUCCESS) "CHECK-IN written ${checkInPayload.hex()} total ${elapsed()}s"
                else "write failed status=$status",
            )
            g.disconnect()
        }
    }

    private fun scanForTeacher() {
        val adapter = manager.adapter ?: return log("no Bluetooth adapter")
        if (!adapter.isEnabled) return log("Bluetooth is off")
        val scanner = adapter.bluetoothLeScanner ?: return log("scanning not supported")
        checkInStart = SystemClock.elapsedRealtime()
        val filter = ScanFilter.Builder().setServiceUuid(ParcelUuid(TEACHER_SVC)).build()
        val settings = ScanSettings.Builder().setScanMode(ScanSettings.SCAN_MODE_LOW_LATENCY).build()
        scanner.startScan(listOf(filter), settings, scanCallback)
        log("scanning for teacher $TEACHER_SVC")
    }

    // --- teacher: scan for student roll-number beacons (UUID a71c5e20-...) and pass them to Dart ---

    private val lastReported = HashMap<String, Long>()

    private val rollCallback = object : ScanCallback() {
        override fun onScanResult(callbackType: Int, r: ScanResult) {
            val now = SystemClock.elapsedRealtime()
            for (u in r.scanRecord?.serviceUuids ?: return) {
                val s = u.uuid.toString()
                if (!s.startsWith("a71c5e20")) continue
                // ~10 adverts/s per phone; 300 phones would flood the channel, so report each at most every 2 s
                if (now - (lastReported[s] ?: 0L) < 2000) continue
                lastReported[s] = now
                main.post { channel.invokeMethod("rollSeen", mapOf("uuid" to s, "rssi" to r.rssi, "addr" to r.device.address)) }
            }
        }

        override fun onBatchScanResults(results: MutableList<ScanResult>) = results.forEach { onScanResult(0, it) }
        override fun onScanFailed(errorCode: Int) = log("roll scan failed code=$errorCode")
    }

    private fun startRollScan() {
        val adapter = manager.adapter ?: return log("no Bluetooth adapter")
        if (!adapter.isEnabled) return log("Bluetooth is off")
        val scanner = adapter.bluetoothLeScanner ?: return log("scanning not supported")
        // A filter (here: first 4 UUID bytes) keeps the scan running with the screen off; unfiltered scans pause.
        val filter = ScanFilter.Builder().setServiceUuid(
            ParcelUuid.fromString("a71c5e20-0000-0000-0000-000000000000"),
            ParcelUuid.fromString("ffffffff-0000-0000-0000-000000000000"),
        ).build()
        val settings = ScanSettings.Builder().setScanMode(ScanSettings.SCAN_MODE_LOW_LATENCY).build()
        scanner.stopScan(rollCallback)
        lastReported.clear()
        scanner.startScan(listOf(filter), settings, rollCallback)
        log("scanning for roll beacons a71c5e20-*")
    }

    private fun stop() {
        if (neededPerms().all { activity.checkSelfPermission(it) == PackageManager.PERMISSION_GRANTED }) {
            manager.adapter?.bluetoothLeAdvertiser?.stopAdvertising(advCallback)
            manager.adapter?.bluetoothLeScanner?.stopScan(scanCallback)
            manager.adapter?.bluetoothLeScanner?.stopScan(rollCallback)
            gatt?.disconnect()
            gattServer?.close()
        }
        gattServer = null
        log("stopped")
    }
}
