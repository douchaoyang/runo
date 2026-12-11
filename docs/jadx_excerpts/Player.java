package com.demo.sdk;

import android.content.Context;
import android.graphics.Bitmap;
import android.media.AudioTrack;
import android.os.Handler;
import android.text.TextUtils;
import android.view.TextureView;
import android.view.ViewTreeObserver;
import com.demo.sdk.Enums;
import java.io.File;

/* loaded from: classes.dex */
public class Player {
    private Enums.Pipe A;
    private String B;
    private int C;
    private Enums.Resolution F;
    private int H;
    private long J;
    Handler a;
    private OnStateChangedListener b;
    private OnVideoSizeChangedListener c;
    private OnRecordStateChangedListener d;
    private OnVideoReceivedListener e;
    private OnPipeChangedListener f;
    private OnTimeoutListener g;
    private OnGetYUVDataListener h;
    private int j;
    private String k;
    private String l;
    private String m;
    private String n;
    private AudioTrack o;
    private byte[] p;
    private DisplayView q;
    private DisplayView r;
    private Enums.Transport s;
    private int u;
    private int v;
    private String w;
    private String x;
    private Runnable y;
    private Enums.State i = Enums.State.IDLE;
    private final Object t = new Object();
    private boolean z = false;
    private boolean D = false;
    private boolean E = false;
    private boolean G = true;
    private int I = 5000;

    public interface OnGetYUVDataListener {
        void onResult(int i, int i2, byte[] bArr, byte[] bArr2, byte[] bArr3);
    }

    public interface OnPipeChangedListener {
        void onChanged(Enums.Pipe pipe);
    }

    public interface OnRecordStateChangedListener {
        void onStateChanged(boolean z);
    }

    public interface OnStateChangedListener {
        void onStateChanged(Enums.State state);
    }

    public interface OnTimeoutListener {
        void onTimeout();
    }

    public interface OnVideoReceivedListener {
        void onReceived();
    }

    public interface OnVideoSizeChangedListener {
        void onVideoScaledSizeChanged(int i, int i2);

        void onVideoSizeChanged(int i, int i2);
    }

    private native boolean jniBeginRecord(int i, String str);

    private native boolean jniEndRecord(int i);

    private native boolean jniPlay(String str, int i);

    private native boolean jniSetAudioOutput(int i, boolean z);

    private native void jniSetLogLevel(int i);

    private native boolean jniSetRecordFrameRate(int i, int i2);

    private native boolean jniStop(int i);

    private static native String jniVersion();

    static {
        System.loadLibrary("mp4v2");
        System.loadLibrary("demo.sdk");
    }

    private void jniOnClientCreated(int i) {
        this.j = i;
        jniSetAudioOutput(i, this.G);
    }

    private void jniOnStateChanged(int i) {
        setState(Enums.State.values()[i]);
    }

    private void jniOnVideoInfo(String str, String str2) {
        this.k = str;
        this.l = str2;
    }

    private void jniOnAudioInfo(String str, String str2, int i, int i2) {
        if (i == -1 || i2 == -1) {
            return;
        }
        this.m = str;
        this.n = str2;
        int i3 = i2 == 1 ? 4 : 12;
        this.o = new AudioTrack(3, i, i3, 2, AudioTrack.getMinBufferSize(i, i3, 2) * 4, 1);
        this.o.play();
    }

    private void jniOnVideo(final int i, final int i2, final byte[] bArr, final byte[] bArr2, final byte[] bArr3) {
        if (this.E && this.h != null) {
            this.a.post(new Runnable() { // from class: com.demo.sdk.Player.1
                @Override // java.lang.Runnable
                public void run() {
                    Player.this.h.onResult(i, i2, bArr, bArr2, bArr3);
                }
            });
        }
        this.J = System.currentTimeMillis();
        boolean z = true;
        if (!this.D) {
            this.D = true;
            if (this.e != null) {
                this.a.post(new Runnable() { // from class: com.demo.sdk.Player.3
                    @Override // java.lang.Runnable
                    public void run() {
                        Player.this.e.onReceived();
                    }
                });
            }
        }
        if (this.v == i && this.u == i2) {
            z = false;
        }
        this.v = i;
        this.u = i2;
        if (this.c != null && z) {
            this.a.post(new Runnable() { // from class: com.demo.sdk.Player.4
                @Override // java.lang.Runnable
                public void run() {
                    Player.this.c.onVideoSizeChanged(i, i2);
                }
            });
        }
        if (z) {
            if (i == 320) {
                this.F = Enums.Resolution.RES_QVGA;
            } else if (i == 640) {
                this.F = Enums.Resolution.RES_VGA;
            } else if (i == 1280) {
                this.F = Enums.Resolution.RES_720P;
            }
        }
        DisplayView displayView = this.q;
        if (displayView != null) {
            displayView.a(i, i2, bArr, bArr2, bArr3);
        }
        DisplayView displayView2 = this.r;
        if (displayView2 != null) {
            displayView2.a(i, i2, bArr, bArr2, bArr3);
        }
    }

    public void startGetYUVData(boolean z) {
        this.E = z;
    }

    private void jniOnAudio(byte[] bArr) {
        this.J = System.currentTimeMillis();
        synchronized (this.t) {
            this.p = bArr;
            this.t.notify();
        }
    }

    void a(Runnable runnable) {
        if (stop()) {
            this.y = runnable;
        } else {
            runnable.run();
        }
    }

    /* JADX INFO: Access modifiers changed from: private */
    public void setState(final Enums.State state) {
        this.i = state;
        switch (this.i) {
            case PLAYING:
                new Thread(new Runnable() { // from class: com.demo.sdk.Player.5
                    @Override // java.lang.Runnable
                    public void run() {
                        while (true) {
                            if (Player.this.J <= 0 || System.currentTimeMillis() - Player.this.J <= Player.this.I) {
                                if (Player.this.i != Enums.State.PLAYING) {
                                    Player.this.J = 0L;
                                    return;
                                }
                                try {
                                    Thread.sleep(100L);
                                } catch (InterruptedException unused) {
                                }
                            } else {
                                Player.this.a.post(new Runnable() { // from class: com.demo.sdk.Player.5.1
                                    @Override // java.lang.Runnable
                                    public void run() {
                                        Player.this.stop();
                                    }
                                });
                                Player.this.J = 0L;
                                if (Player.this.g != null) {
                                    Player.this.a.post(new Runnable() { // from class: com.demo.sdk.Player.5.2
                                        @Override // java.lang.Runnable
                                        public void run() {
                                            Player.this.g.onTimeout();
                                        }
                                    });
                                    return;
                                }
                                return;
                            }
                        }
                    }
                }).start();
                new Thread(new Runnable() { // from class: com.demo.sdk.Player.6
                    @Override // java.lang.Runnable
                    public void run() {
                        while (Player.this.i == Enums.State.PLAYING) {
                            synchronized (Player.this.t) {
                                try {
                                    Player.this.t.wait();
                                } catch (InterruptedException unused) {
                                }
                            }
                            if (Player.this.o != null && Player.this.p != null && Player.this.p.length > 0) {
                                try {
                                    Player.this.o.write(Player.this.p, 0, Player.this.p.length);
                                } catch (Exception unused2) {
                                }
                            }
                        }
                    }
                }).start();
                break;
            case IDLE:
                AudioTrack audioTrack = this.o;
                if (audioTrack != null) {
                    if (audioTrack.getState() == 3) {
                        this.o.flush();
                        this.o.stop();
                    }
                    this.o.release();
                }
                synchronized (this.t) {
                    this.t.notify();
                }
                Runnable runnable = this.y;
                if (runnable != null) {
                    runnable.run();
                    this.y = null;
                }
                this.D = false;
                this.u = 0;
                this.v = 0;
                this.j = 0;
                System.gc();
                break;
        }
        this.a.post(new Runnable() { // from class: com.demo.sdk.Player.7
            @Override // java.lang.Runnable
            public void run() {
                if (Player.this.b != null) {
                    Player.this.b.onStateChanged(state);
                }
            }
        });
    }

    private void setRecordState(boolean z) {
        int i;
        this.z = z;
        if (z && (i = this.H) > 0) {
            jniSetRecordFrameRate(this.j, i);
        }
        OnRecordStateChangedListener onRecordStateChangedListener = this.d;
        if (onRecordStateChangedListener != null) {
            onRecordStateChangedListener.onStateChanged(this.z);
        }
    }

    public Player(Context context) {
        this.a = new Handler(context.getMainLooper());
    }

    public String version() {
        return jniVersion();
    }

    public boolean stop() {
        if (this.z) {
            endRecord();
        }
        if (this.i != Enums.State.PLAYING && this.i != Enums.State.PREPARING) {
            return false;
        }
        boolean jniStop = jniStop(this.j);
        DisplayView displayView = this.q;
        if (displayView != null && displayView.getGLTextureView() != null) {
            this.q.getGLTextureView().setPaused(true);
        }
        DisplayView displayView2 = this.r;
        if (displayView2 == null || displayView2.getGLTextureView() == null) {
            return jniStop;
        }
        this.r.getGLTextureView().setPaused(true);
        return jniStop;
    }

    public boolean beginRecord(String str, String str2) {
        File file = new File(str);
        boolean z = false;
        if (!file.exists() && !file.mkdirs()) {
            return false;
        }
        if (this.i == Enums.State.PLAYING) {
            if (jniBeginRecord(this.j, str + "/" + str2 + ".mp4")) {
                z = true;
            }
        }
        setRecordState(z);
        return z;
    }

    public boolean endRecord() {
        boolean jniEndRecord = jniEndRecord(this.j);
        setRecordState(!jniEndRecord);
        System.gc();
        return jniEndRecord;
    }

    public String getVideoCodecName() {
        return this.k;
    }

    public String getVideoCodecLongName() {
        return this.l;
    }

    public String getAudioCodecName() {
        return this.m;
    }

    public String getAudioCodecLongName() {
        return this.n;
    }

    public Enums.State getState() {
        return this.i;
    }

    public Enums.Transport getTransport() {
        return this.s;
    }

    public int getVideoHeight() {
        return this.u;
    }

    public int getVideoWidth() {
        return this.v;
    }

    public boolean isRecording() {
        return this.z;
    }

    public void setDisplayView(Context context, DisplayView displayView, DisplayView displayView2, int i) {
        this.q = displayView;
        this.r = displayView2;
        DisplayView displayView3 = this.q;
        if (displayView3 != null) {
            ViewTreeObserver viewTreeObserver = displayView3.getViewTreeObserver();
            if (viewTreeObserver.isAlive()) {
                viewTreeObserver.addOnGlobalLayoutListener(new ViewTreeObserver.OnGlobalLayoutListener() { // from class: com.demo.sdk.Player.8
                    @Override // android.view.ViewTreeObserver.OnGlobalLayoutListener
                    public void onGlobalLayout() {
                        Compatibility.removeOnGlobalLayoutListener(Player.this.q.getViewTreeObserver(), this);
                        Player player = Player.this;
                        player.setState(player.i);
                    }
                });
            }
            this.q.a(context, i, 1);
        }
        DisplayView displayView4 = this.r;
        if (displayView4 != null) {
            ViewTreeObserver viewTreeObserver2 = displayView4.getViewTreeObserver();
            if (viewTreeObserver2.isAlive()) {
                viewTreeObserver2.addOnGlobalLayoutListener(new ViewTreeObserver.OnGlobalLayoutListener() { // from class: com.demo.sdk.Player.9
                    @Override // android.view.ViewTreeObserver.OnGlobalLayoutListener
                    public void onGlobalLayout() {
                        Compatibility.removeOnGlobalLayoutListener(Player.this.r.getViewTreeObserver(), this);
                        Player player = Player.this;
                        player.setState(player.i);
                    }
                });
            }
            this.r.a(context, i, 2);
        }
    }

    public boolean play(Enums.Pipe pipe, Enums.Transport transport) {
        String str;
        if (this.i != Enums.State.IDLE) {
            return false;
        }
        DisplayView displayView = this.q;
        if (displayView != null && displayView.getGLTextureView() != null) {
            this.q.getGLTextureView().setPaused(false);
        }
        DisplayView displayView2 = this.r;
        if (displayView2 != null && displayView2.getGLTextureView2() != null) {
            this.r.getGLTextureView2().setPaused(false);
        }
        String str2 = "";
        switch (pipe) {
            case H264_PRIMARY:
                str2 = "/cam1/h264";
                break;
            case H264_SECONDARY:
                str2 = "/cam1/h264-1";
                break;
            case MJPEG_PRIMARY:
                str2 = "/cam1/mpeg4";
                break;
            case MJPEG_SECONDARY:
                str2 = "/cam1/mpeg4-1";
                break;
        }
        if (TextUtils.isEmpty(this.w) && TextUtils.isEmpty(this.x)) {
            str = "rtsp://" + this.B + ":" + this.C + str2;
        } else {
            str = "rtsp://" + this.w + ":" + this.x + "@" + this.B + ":" + this.C + str2;
        }
        boolean jniPlay = jniPlay(str, transport.ordinal());
        this.A = pipe;
        this.s = transport;
        return jniPlay;
    }

    public void changePipe(Enums.Pipe pipe) {
        if (pipe == null || this.B == null || this.s == null || pipe == this.A) {
            return;
        }
        this.A = pipe;
        a(new Runnable() { // from class: com.demo.sdk.Player.10
            @Override // java.lang.Runnable
            public void run() {
                Player player = Player.this;
                player.play(player.A, Player.this.s);
                if (Player.this.f != null) {
                    Player.this.f.onChanged(Player.this.A);
                }
            }
        });
    }

    public Bitmap takePhoto() {
        DisplayView displayView = this.q;
        if (displayView == null) {
            return null;
        }
        return displayView.a();
    }

    public Enums.Resolution getResolution() {
        return this.F;
    }

    public void setAudioOutput(boolean z) {
        this.G = z;
        int i = this.j;
        if (i > 0) {
            jniSetAudioOutput(i, z);
        }
    }

    public boolean getAudioOutput() {
        return this.G;
    }

    public void setRecordFrameRate(int i) {
        this.H = i;
    }

    public void setTimeout(int i) {
        this.I = i;
    }

    public TextureView getTextureView() {
        return this.q.getGLTextureView();
    }

    public TextureView getTextureView2() {
        return this.r.getGLTextureView2();
    }

    void a(Enums.LogLevel logLevel) {
        jniSetLogLevel(logLevel.ordinal());
    }

    void a(String str) {
        this.B = str;
    }

    void a(int i) {
        this.C = i;
    }

    void b(String str) {
        this.w = str;
    }

    void c(String str) {
        this.x = str;
    }

    public void setOnStateChangedListener(OnStateChangedListener onStateChangedListener) {
        this.b = onStateChangedListener;
    }

    public void setOnVideoSizeChangedListener(OnVideoSizeChangedListener onVideoSizeChangedListener) {
        this.c = onVideoSizeChangedListener;
    }

    public void setOnRecordStateChangedListener(OnRecordStateChangedListener onRecordStateChangedListener) {
        this.d = onRecordStateChangedListener;
    }

    public void setOnVideoReceivedListener(OnVideoReceivedListener onVideoReceivedListener) {
        this.e = onVideoReceivedListener;
    }

    public void setOnPipeChangedListener(OnPipeChangedListener onPipeChangedListener) {
        this.f = onPipeChangedListener;
    }

    public void setOnTimeoutListener(OnTimeoutListener onTimeoutListener) {
        this.g = onTimeoutListener;
    }

    public void setOnGetYUVDataListener(OnGetYUVDataListener onGetYUVDataListener) {
        this.h = onGetYUVDataListener;
    }
}
