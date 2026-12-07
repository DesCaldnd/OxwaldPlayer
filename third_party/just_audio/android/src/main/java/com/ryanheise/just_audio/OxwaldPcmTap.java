package com.ryanheise.just_audio;

import android.os.SystemClock;
import androidx.media3.common.util.Util;
import java.nio.ByteBuffer;
import java.util.concurrent.atomic.AtomicReference;

/** Local, opt-in PCM output from the active Oxwald player. */
public final class OxwaldPcmTap {
    public interface Consumer {
        void frame(long timeNs, int sampleRate, int channels, int encoding, int epoch, long firstFrame, byte[] pcm);
    }

    interface PlaybackRoute {
        boolean select(int deviceId);
    }

    private static final AtomicReference<Consumer> CONSUMER = new AtomicReference<>();
    private static volatile OxwaldPcmTap active;
    private static PlaybackRoute route;

    private int sampleRate;
    private int channels;
    private int encoding;
    private int frameSize;
    private int epoch;
    private long nextFrame;
    private volatile boolean playing;

    public static boolean subscribe(Consumer consumer) {
        return CONSUMER.compareAndSet(null, consumer);
    }

    public static void unsubscribe(Consumer consumer) {
        CONSUMER.compareAndSet(consumer, null);
    }

    /** Called on the Android application thread. */
    public static boolean selectRoute(int deviceId) {
        return route != null && route.select(deviceId);
    }

    void attach(PlaybackRoute playbackRoute) {
        route = playbackRoute;
        active = this;
    }

    void detach() {
        playing = false;
        if (active == this) {
            active = null;
            route = null;
        }
    }

    void setPlaying(boolean value) {
        playing = value;
    }

    void flush(int rate, int channelCount, int pcmEncoding) {
        sampleRate = rate;
        channels = channelCount;
        encoding = pcmEncoding;
        frameSize = Util.getPcmFrameSize(pcmEncoding, channelCount);
        nextFrame = 0;
        epoch++;
    }

    void handleBuffer(ByteBuffer data) {
        if (frameSize <= 0 || sampleRate <= 0) return;
        long firstFrame = nextFrame;
        nextFrame += data.remaining() / frameSize;
        Consumer target = CONSUMER.get();
        if (active != this || !playing || target == null || !data.hasRemaining()) return;
        ByteBuffer input = data.asReadOnlyBuffer();
        int packetSize = 32768 / frameSize * frameSize;
        if (packetSize == 0) return;
        long now = SystemClock.elapsedRealtimeNanos();
        long index = firstFrame;
        while (input.hasRemaining()) {
            byte[] pcm = new byte[Math.min(input.remaining(), packetSize)];
            input.get(pcm);
            long offsetNs = (index - firstFrame) * 1_000_000_000L / sampleRate;
            target.frame(now + offsetNs, sampleRate, channels, encoding, epoch, index, pcm);
            index += pcm.length / frameSize;
        }
    }
}
