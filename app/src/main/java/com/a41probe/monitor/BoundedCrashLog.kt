package com.a41probe.monitor

import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.io.PrintWriter
import java.io.Writer
import java.nio.ByteBuffer
import java.nio.charset.CodingErrorAction
import java.nio.file.AtomicMoveNotSupportedException
import java.nio.file.Files
import java.nio.file.StandardCopyOption

/** Newest-first crash history with bounded input, output, and stack rendering. */
internal object BoundedCrashLog {
    const val MAX_LINES = 2000
    const val MAX_BYTES = 256 * 1024
    private const val MARKER = "\n[日志已截断]"

    @Synchronized
    fun append(file: File, header: String, throwable: Throwable) {
        val writer = LimitedWriter(MAX_BYTES)
        writer.write(header)
        throwable.printStackTrace(PrintWriter(writer))
        writer.write("\n----\n")
        val newest = writer.toString() + if (writer.truncated) MARKER else ""
        val previous = if (file.exists()) readPrefix(file) else ""
        val content = bounded(newest + "\n" + previous).toByteArray(Charsets.UTF_8)
        file.parentFile?.mkdirs()
        val temporary = File(file.parentFile, file.name + ".tmp")
        try {
            FileOutputStream(temporary).use { stream ->
                stream.write(content)
                stream.fd.sync()
            }
            try {
                Files.move(temporary.toPath(), file.toPath(),
                    StandardCopyOption.REPLACE_EXISTING, StandardCopyOption.ATOMIC_MOVE)
            } catch (_: AtomicMoveNotSupportedException) {
                Files.move(temporary.toPath(), file.toPath(), StandardCopyOption.REPLACE_EXISTING)
            }
        } finally {
            temporary.delete()
        }
    }

    fun bounded(text: String): String {
        val lines = text.lineSequence().take(MAX_LINES + 1).toList()
        val tooManyLines = lines.size > MAX_LINES
        val prefix = if (tooManyLines) lines.take(MAX_LINES - 1).joinToString("\n") else text
        if (!tooManyLines && prefix.toByteArray(Charsets.UTF_8).size <= MAX_BYTES) return prefix
        val clipped = utf8Prefix(prefix, MAX_BYTES - MARKER.toByteArray(Charsets.UTF_8).size)
            .lineSequence().take(MAX_LINES - 1).joinToString("\n").trimEnd('\n')
        return clipped + MARKER
    }

    private fun utf8Prefix(text: String, byteLimit: Int): String {
        var low = 0
        var high = minOf(text.length, byteLimit)
        while (low < high) {
            val middle = low + (high - low + 1) / 2
            if (text.substring(0, middle).toByteArray(Charsets.UTF_8).size <= byteLimit) low = middle
            else high = middle - 1
        }
        if (low > 0 && low < text.length && Character.isHighSurrogate(text[low - 1])) low--
        return text.substring(0, low)
    }

    private fun readPrefix(file: File): String {
        val buffer = ByteArray(MAX_BYTES)
        var size = 0
        FileInputStream(file).use { stream ->
            while (size < buffer.size) {
                val count = stream.read(buffer, size, buffer.size - size)
                if (count < 0) break
                size += count
            }
        }
        return Charsets.UTF_8.newDecoder()
            .onMalformedInput(CodingErrorAction.IGNORE)
            .onUnmappableCharacter(CodingErrorAction.IGNORE)
            .decode(ByteBuffer.wrap(buffer, 0, size)).toString()
    }

    private class LimitedWriter(private val limit: Int) : Writer() {
        private val text = StringBuilder()
        var truncated = false
            private set
        override fun write(chars: CharArray, offset: Int, length: Int) {
            val count = minOf(length, limit - text.length)
            if (count > 0) text.append(chars, offset, count)
            if (count < length) truncated = true
        }
        override fun flush() = Unit
        override fun close() = Unit
        override fun toString(): String = text.toString()
    }
}
