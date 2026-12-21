package cn.gravitylab.step;

import java.io.DataInputStream;
import java.io.IOException;
import java.io.OutputStream;

// 所有网络字节的解释都集中在此，界面层只使用已验证的快照。
final class Board {
    final int flags, status, x, y, ax, ay, vx, vy, selection, landed;
    final int[] height = new int[3];
    final int[] steps = new int[3];
    final int centiseconds, impacts;
    final boolean maze, trial, started, phone, demo, offline, calibrating;
    static final String[] STATE = {"传感器正常","正在校准","校准成功","传感器异常","校准超时",
        "拨码模拟","已回中","已复位","等待起跑","实验进行中","实验完成","正在连接","手机控制","迷宫挑战","踩中陷阱","挑战成功"};

    private Board(byte[] p) throws IOException {
        flags = p[3]&255;
        status = p[4]&255;
        x = word(p,5);
        y = p[7]&255;
        ax = p[8];
        ay = p[9];
        vx = word(p,10);
        vy = word(p,12);
        for (int i=0; i<3; i++) {
            height[i] = p[14+i]&255;
            steps[i] = p[17+i]&255;
        }
        selection = (p[20]&255)>>3;
        landed = p[20]&7;
        trial = (flags&1)!=0;
        started = (flags&2)!=0;
        phone = (flags&4)!=0;
        demo = (flags&8)!=0;
        offline = (flags&16)!=0;
        calibrating = (flags&32)!=0;
        maze=(flags&64)!=0;
        if (maze) {
            int packed=(word(p,14)&65535) | (word(p,16)<<16);
            centiseconds=decimal(packed,5);
            impacts=decimal(packed>>>20,3);
        } else {
            centiseconds=0;
            impacts=0;
        }
        if (flags>=128 || (maze && trial) || status>=STATE.length || selection>2 || x<0 || x>=320 || y>=240)
            throw new IOException("状态字段越界");
    }

    private static int decimal(int packed,int digits) throws IOException {
        int total=0;
        for (int n=digits-1;n>=0;n--) {
            int d=(packed>>>(4*n))&15;
            if (d>9) throw new IOException("迷宫成绩格式错误");
            total=total*10+d;
        }
        return total;
    }

    private static int word(byte[] p, int n) {
        return (short)((p[n]&255) | (p[n+1]<<8));
    }

    private static byte sum(byte[] p) {
        int total=0;
        for (int i=0; i<p.length-1; i++) total+=p[i];
        return (byte)total;
    }

    static byte[] command(int number, int key, boolean phone, int ax, int ay) {
        int flags=key;
        if (phone) flags|=16;
        byte[] p={(byte)0xa5,0x5a,(byte)number,(byte)flags,(byte)ax,(byte)ay,0};
        p[6]=sum(p);
        return p;
    }

    static Board exchange(DataInputStream in, OutputStream out, byte[] cmd) throws IOException {
        out.write(cmd);
        out.flush();
        byte[] p=new byte[22];
        in.readFully(p);
        if (p[0]!='G' || p[1]!='L' || p[2]!=cmd[2] || p[21]!=sum(p))
            throw new IOException("应答未匹配");
        return new Board(p);
    }
}
