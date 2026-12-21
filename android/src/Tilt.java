package cn.gravitylab.step;

// 在手机自身的坐标系中跟踪重力方向。陀螺仪负责快速转动，
// 重力传感器（或低通加速度计）负责校正漂移，最后再映射到屏幕方向。
final class Tilt {
    private float x,y,z;
    private boolean initialized;
    private long lastGyro;
    int ax,ay;

    void gyro(float wx,float wy,float wz,long nanos) {
        float dt=(nanos-lastGyro)*1e-9f;
        lastGyro=nanos;
        if (!initialized || dt<=0 || dt>0.08f) return;
        // 固定的重力向量在手机坐标系中的变化为 g × 角速度。
        float dx=(y*wz-z*wy)*dt;
        float dy=(z*wx-x*wz)*dt;
        float dz=(x*wy-y*wx)*dt;
        x+=dx;
        y+=dy;
        z+=dz;
    }

    void sample(float sx,float sy,float sz,int rotation,boolean fallback,long nanos) {
        float weight=0.45f;
        if (fallback) weight=0.16f;
        if (lastGyro>0 && Math.abs(nanos-lastGyro)<100000000L) weight=0.09f;
        if (!initialized) weight=1;
        initialized=true;
        x+=weight*(sx-x);
        y+=weight*(sy-y);
        z+=weight*(sz-z);

        float u=x,v=y;
        switch (rotation) {
            case 1: u=-y; v=x; break;
            case 2: u=-x; v=-y; break;
            case 3: u=y; v=-x; break;
        }
        ax=scale(-u);
        ay=scale(v);
    }
    private static int scale(float a) {
        if (Math.abs(a)<0.25f) return 0;
        return Math.max(-64,Math.min(64,Math.round(a*64f/9.80665f)));
    }
}
