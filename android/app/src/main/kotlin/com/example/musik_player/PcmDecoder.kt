package com.example.musik_player

import android.content.Context
import android.media.AudioFormat
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.net.Uri
import java.io.File
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin

/**
 * Mengubah file audio menjadi PCM 16-bit mono dengan sample rate rendah,
 * untuk dianalisis di sisi Dart. Memakai decoder bawaan Android.
 */
object PcmDecoder {
    private const val MAX_SECONDS = 20 * 60
    private const val TIMEOUT_US = 10_000L

    fun decode(context: Context, source: String, output: File, targetRate: Int) {
        val extractor = MediaExtractor()
        var codec: MediaCodec? = null
        try {
            if (source.startsWith("content:")) {
                extractor.setDataSource(context, Uri.parse(source), null)
            } else {
                extractor.setDataSource(source)
            }
            val track = (0 until extractor.trackCount).firstOrNull {
                extractor.getTrackFormat(it).getString(MediaFormat.KEY_MIME)
                    ?.startsWith("audio/") == true
            } ?: error("Tidak ada trek audio")
            extractor.selectTrack(track)
            val format = extractor.getTrackFormat(track)
            codec = MediaCodec.createDecoderByType(format.getString(MediaFormat.KEY_MIME)!!)
            codec.configure(format, null, null, 0)
            codec.start()

            output.outputStream().buffered().use { stream ->
                val writer = Resampler(targetRate, targetRate * MAX_SECONDS) {
                    stream.write(it and 0xff)
                    stream.write((it shr 8) and 0xff)
                }
                var rate = format.getInteger(MediaFormat.KEY_SAMPLE_RATE)
                var channels = format.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
                var float = false
                val info = MediaCodec.BufferInfo()
                var inputDone = false
                var idle = 0
                while (!writer.full) {
                    if (!inputDone) {
                        val index = codec.dequeueInputBuffer(TIMEOUT_US)
                        if (index >= 0) {
                            val size = extractor.readSampleData(codec.getInputBuffer(index)!!, 0)
                            if (size < 0) {
                                codec.queueInputBuffer(
                                    index, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM,
                                )
                                inputDone = true
                            } else {
                                codec.queueInputBuffer(index, 0, size, extractor.sampleTime, 0)
                                extractor.advance()
                            }
                        }
                    }
                    val index = codec.dequeueOutputBuffer(info, TIMEOUT_US)
                    if (index == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                        val out = codec.outputFormat
                        rate = out.getInteger(MediaFormat.KEY_SAMPLE_RATE)
                        channels = out.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
                        float = out.containsKey(MediaFormat.KEY_PCM_ENCODING) &&
                            out.getInteger(MediaFormat.KEY_PCM_ENCODING) ==
                            AudioFormat.ENCODING_PCM_FLOAT
                    } else if (index >= 0) {
                        idle = 0
                        val buffer = codec.getOutputBuffer(index)!!
                        buffer.position(info.offset)
                        buffer.limit(info.offset + info.size)
                        writer.add(buffer.order(ByteOrder.nativeOrder()), rate, channels, float)
                        codec.releaseOutputBuffer(index, false)
                        if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) break
                    } else if (inputDone && ++idle > 500) {
                        // Sebagian decoder tidak menandai akhir untuk file rusak.
                        break
                    }
                }
                check(writer.written > 0) { "File tidak menghasilkan audio" }
            }
        } finally {
            codec?.release()
            extractor.release()
        }
    }

    /** Gabung kanal, saring nada tinggi (anti-aliasing), lalu turunkan rate. */
    private class Resampler(
        private val targetRate: Int,
        private val limit: Int,
        private val write: (Int) -> Unit,
    ) {
        var written = 0
            private set
        val full get() = written >= limit

        private var rate = 0
        private var filters = emptyList<LowPass>()
        private var previous = 0.0
        private var position = 0.0 // Letak sampel keluaran berikutnya.

        fun add(buffer: ByteBuffer, sourceRate: Int, channels: Int, float: Boolean) {
            if (sourceRate != rate) {
                rate = sourceRate
                filters = List(2) { LowPass(targetRate * 0.4, sourceRate.toDouble()) }
            }
            val step = sourceRate.toDouble() / targetRate
            val frameSize = channels * if (float) 4 else 2
            while (buffer.remaining() >= frameSize && !full) {
                var sum = 0.0
                repeat(channels) {
                    sum += if (float) buffer.float.toDouble() else buffer.short / 32768.0
                }
                var value = sum / channels
                for (filter in filters) value = filter.next(value)
                while (position <= 1.0 && !full) {
                    val sample = previous + (value - previous) * position
                    write((sample * 32767).toInt().coerceIn(-32768, 32767))
                    written++
                    position += step
                }
                position -= 1.0
                previous = value
            }
        }
    }

    private class LowPass(cutoff: Double, rate: Double) {
        private val w = 2 * PI * cutoff / rate
        private val alpha = sin(w) / (2 * 0.7071)
        private val a0 = 1 + alpha
        private val b0 = (1 - cos(w)) / 2 / a0
        private val b1 = (1 - cos(w)) / a0
        private val a1 = -2 * cos(w) / a0
        private val a2 = (1 - alpha) / a0
        private var x1 = 0.0
        private var x2 = 0.0
        private var y1 = 0.0
        private var y2 = 0.0

        fun next(x: Double): Double {
            val y = b0 * x + b1 * x1 + b0 * x2 - a1 * y1 - a2 * y2
            x2 = x1
            x1 = x
            y2 = y1
            y1 = y
            return y
        }
    }
}
