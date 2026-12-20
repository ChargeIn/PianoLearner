package org.flop.plugin.android.piano_connector

import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.media.midi.MidiDevice
import android.media.midi.MidiDeviceInfo
import android.media.midi.MidiManager
import android.media.midi.MidiOutputPort
import android.media.midi.MidiReceiver
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.widget.Toast
import androidx.annotation.RequiresApi
import org.godotengine.godot.Godot
import org.godotengine.godot.plugin.GodotPlugin
import org.godotengine.godot.plugin.SignalInfo
import org.godotengine.godot.plugin.UsedByGodot

const val noteEventSignal = "noteEventHandler"

class PianoConnectorAndroidPlugin(godot: Godot) : GodotPlugin(godot) {

    val bluetoothHandler = BluetoothHandler(this, this.activity!!)

    @RequiresApi(Build.VERSION_CODES.M)
    val midiManager =
        this.activity!!.applicationContext!!.getSystemService(Context.MIDI_SERVICE) as MidiManager

    var midiDevice: MidiDevice? = null
    var connectedPort: MidiOutputPort? = null
    private var connectedAddress: String? = null

    // the BLE MIDI service removes the device once the bluetooth link to the piano is gone
    private val midiDeviceCallback = object : MidiManager.DeviceCallback() {
        override fun onDeviceRemoved(device: MidiDeviceInfo) {
            if (device.id == midiDevice?.info?.id) {
                handleDisconnect()
            }
        }
    }

    // backup for the MIDI callback: the bluetooth link drops or bluetooth gets turned off
    private val bluetoothReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            when (intent.action) {
                BluetoothDevice.ACTION_ACL_DISCONNECTED -> {
                    val device: BluetoothDevice? =
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                            intent.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE, BluetoothDevice::class.java)
                        } else {
                            @Suppress("DEPRECATION")
                            intent.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE)
                        }
                    if (device != null && device.address == connectedAddress) {
                        handleDisconnect()
                    }
                }

                BluetoothAdapter.ACTION_STATE_CHANGED -> {
                    val state = intent.getIntExtra(BluetoothAdapter.EXTRA_STATE, BluetoothAdapter.ERROR)
                    if (state == BluetoothAdapter.STATE_TURNING_OFF || state == BluetoothAdapter.STATE_OFF) {
                        handleDisconnect()
                    }
                }
            }
        }
    }
    private var isWatchingConnection = false

    override fun getPluginName() = BuildConfig.GODOT_PLUGIN_NAME

    fun emitSignal(signalName: String, signalArgs: Any) {
        super.emitSignal(signalName, signalArgs)
    }

    @RequiresApi(Build.VERSION_CODES.S)
    @UsedByGodot
    fun scanBLEDevices() {
        this.bluetoothHandler.startScan()
    }

    @UsedByGodot
    fun stopScan() {
        this.bluetoothHandler.stopScan()
    }

    @UsedByGodot
    fun enableLocation() {
        this.bluetoothHandler.enableLocation()
    }

    @UsedByGodot
    fun enableBluetooth() {
        this.bluetoothHandler.enableBluetooth()
    }

    @UsedByGodot
    fun getScanResults(): String {
        return this.bluetoothHandler.devices.joinToString("<,>") { scanResult ->
            val address = scanResult.device.address
            val name = scanResult.scanRecord?.deviceName ?: address
            return@joinToString name.plus(" (IP: ").plus(address).plus(")")
        }
    }

    @RequiresApi(Build.VERSION_CODES.M)
    @UsedByGodot
    fun connectToScanResult(deviceName: String) {
        for (scanResult in this.bluetoothHandler.devices) {
            val address = scanResult.device.address
            val name = scanResult.scanRecord?.deviceName ?: address
            val displayName = name.plus(" (IP: ").plus(address).plus(")")

            if (displayName == deviceName) {
                this.bluetoothHandler.stopScan()

                this.midiManager?.let {
                    it.openBluetoothDevice(
                        scanResult.device,
                        { midiDevice: MidiDevice? ->
                            if (midiDevice == null) {
                                showToast("Could not connect to the piano.")
                                return@openBluetoothDevice
                            }
                            val port = midiDevice.openOutputPort(0)
                            if (port == null) {
                                midiDevice.close()
                                showToast("Could not connect to the piano.")
                                return@openBluetoothDevice
                            }
                            this.closeConnection()
                            this.midiDevice = midiDevice
                            this.connectedPort = port
                            this.connectedAddress = scanResult.device.address
                            port.connect(this.MidiHelper())
                            this.startWatchingConnection()
                            this.emitSignal(
                                bluetoothHandlerState,
                                BluetoothScanState.DEVICE_CONNECTED.state
                            )
                        },
                        Handler(Looper.getMainLooper())
                    )
                }
                return
            }
        }
    }

    private fun startWatchingConnection() {
        if (this.isWatchingConnection) {
            return
        }
        val context = this.activity!!.applicationContext

        this.midiManager.registerDeviceCallback(this.midiDeviceCallback, Handler(Looper.getMainLooper()))

        val filter = IntentFilter().apply {
            addAction(BluetoothDevice.ACTION_ACL_DISCONNECTED)
            addAction(BluetoothAdapter.ACTION_STATE_CHANGED)
        }
        // no androidx helpers here: the Godot export only ships androidx.core 1.8
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            context.registerReceiver(this.bluetoothReceiver, filter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            context.registerReceiver(this.bluetoothReceiver, filter)
        }
        this.isWatchingConnection = true
    }

    private fun stopWatchingConnection() {
        if (!this.isWatchingConnection) {
            return
        }
        this.midiManager.unregisterDeviceCallback(this.midiDeviceCallback)
        try {
            this.activity!!.applicationContext.unregisterReceiver(this.bluetoothReceiver)
        } catch (e: IllegalArgumentException) {
            // was not registered
        }
        this.isWatchingConnection = false
    }

    private fun closeConnection() {
        try {
            this.connectedPort?.close()
            this.midiDevice?.close()
        } catch (e: Exception) {
            Log.w(BuildConfig.GODOT_PLUGIN_NAME, "Could not close the MIDI device", e)
        }
        this.connectedPort = null
        this.midiDevice = null
        this.connectedAddress = null
    }

    // may be called several times for one disconnect (MIDI callback + bluetooth broadcast)
    private fun handleDisconnect() {
        if (this.midiDevice == null) {
            return
        }
        this.stopWatchingConnection()
        this.closeConnection()
        this.emitSignal(bluetoothHandlerState, BluetoothScanState.DEVICE_DISCONNECTED.state)
    }

    private fun showToast(message: String) {
        Toast.makeText(this.activity!!.applicationContext, message, Toast.LENGTH_SHORT).show()
    }

    override fun onMainDestroy() {
        this.stopWatchingConnection()
        this.closeConnection()
        super.onMainDestroy()
    }

    @RequiresApi(Build.VERSION_CODES.S)
    override fun onMainRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String?>?,
        grantResults: IntArray?
    ) {
        super.onMainRequestPermissionsResult(requestCode, permissions, grantResults)

        if (requestCode == this.bluetoothHandler.PERMISSION_REQUEST_CODE) {
            this.bluetoothHandler.onRequestPermissionsResult(permissions, grantResults)
        }
    }

    override fun getPluginSignals(): Set<SignalInfo> {
        return setOf(
            SignalInfo(noteEventSignal, String::class.java),
            SignalInfo(bluetoothHandlerState, String::class.java),
        )
    }

    @RequiresApi(Build.VERSION_CODES.M)
    inner class MidiHelper : MidiReceiver() {
        // This assumes the message has been aligned using a MidiFramer
        // so that the first byte is a status byte (including the offset).
        override fun onSend(msg: ByteArray, offset: Int, cout: Int, t: Long) {
            val reader = MidiMessageReader(msg, offset)

            // https://midi.org/midi-over-bluetooth-low-energy-ble-midi
            try {
                val event = this.parseDataMsg(reader, t.toInt())
                emitSignal(noteEventSignal, event.toString())
                reader.peek1Byte()
            } catch (e: Exception) {
                // TODO: Implement and save in app log
            }
        }

        /**
         * Thank you to
         * https://github.com/LucasAlfare/FLMidi/blob/9c9296af36276d91a6196c721e1f5332bce9e1b2/src/main/kotlin/com/lucasalfare/flmidi/MidiParser.kt
         * https://github.com/philburk/android-midisuite/blob/master/MidiScope/src/main/java/com/mobileer/example/midiscope/MidiPrinter.java
         * for some inspiration
         */
        private fun parseDataMsg(reader: MidiMessageReader, deltaTime: Int): MidiDataEvent {
            val status = reader.read1Byte()
            val channel = status and 0x0F
            val controlCode = (status and 0xFF) shr 4
            val controlType = MidiStatusCodes.fromCode(controlCode)

            return when (controlType) {
                MidiStatusCodes.NoteOn -> {
                    val note = reader.read1Byte()
                    val velocity = reader.read1Byte()
                    val event = NoteOnEvent(
                        deltaTime = deltaTime,
                        channel = channel,
                        note = note,
                        velocity = velocity
                    )
                    return event
                }

                MidiStatusCodes.NoteOff -> {
                    val note = reader.read1Byte()
                    val velocity = reader.read1Byte()
                    NoteOffEvent(
                        deltaTime = deltaTime,
                        channel = channel,
                        note = note,
                        velocity = velocity
                    )
                }

                MidiStatusCodes.PolyphonicKeyPressure -> {
                    val note = reader.read1Byte()
                    val pressure = reader.read1Byte()
                    PolyphonicKeyPressureEvent(
                        deltaTime = deltaTime,
                        channel = channel,
                        note = note,
                        pressure = pressure
                    )
                }

                MidiStatusCodes.ControlChange -> {
                    val controller = reader.read1Byte()
                    val value = reader.read1Byte()
                    ControlChangeEvent(
                        deltaTime = deltaTime,
                        channel = channel,
                        controller = controller,
                        value = value
                    )
                }

                MidiStatusCodes.ProgramChange -> {
                    val program = reader.read1Byte()
                    ProgramChangeEvent(
                        deltaTime = deltaTime,
                        channel = channel,
                        program = program
                    )
                }

                MidiStatusCodes.ChannelPressure -> {
                    val pressure = reader.read1Byte()
                    ChannelPressureEvent(
                        deltaTime = deltaTime,
                        channel = channel,
                        pressure = pressure
                    )
                }

                MidiStatusCodes.PitchBend -> {
                    val lsb = reader.read1Byte()
                    val msb = reader.read1Byte()
                    val bend = (msb shl 7) or lsb
                    PitchBendEvent(deltaTime = deltaTime, channel = channel, bend = bend)
                }
            }
        }
    }
}


