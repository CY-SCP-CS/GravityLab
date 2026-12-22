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

    static final String[] MAZE_STATE={"已暂停","正在校准","时间回溯","传感器离线","校准超时","轨迹回放",
        "编辑地图","本关第一","本关第二","本关第三","正在保存","已存档","存储失败","迷宫挑战","踩中陷阱","挑战成功"};
    final int settings, block, walls;
    final Sandbox box;
    // 旧固件不回传实验种类。保持显示进度，避免把振动相位当作高度。
    final int kind;
    static final String[] EXPERIMENT={"自由落体","弹簧振子","45° 斜面","小角度单摆"};
    static final String[] HINT={
        "比较三球从同一高度落地的用时。",
        "三组弹簧的周期相同，平衡位置随重力改变。",
        "比较三球滑到光滑斜面底端的用时。",
        "等长单摆完成一次往返，重力越强，周期越短。"
    };
    boolean periodic() { return kind==1 || kind==3; }
    double progress(int planet) {
        return Math.max(0,Math.min(112,height[planet]-80))/112.0;
    }
    double phase(int planet) { return 2*Math.PI*progress(planet); }
    double angle(int planet) { return Math.toRadians(15)*Math.cos(phase(planet)); }

    // flags 的最高位标识沙箱。地图每帧只传一行的左半或右半。
    static final class Sandbox {
        static final String[] TOOLS={"擦除","墙体","冰面","泥地","弹板","右推","起点"};
        static final String[] GRAVITY={"倾斜","零重","月球","火星","地球"};
        static final String[] ITEMS={"初速 X","初速 Y","摩擦","弹性","阻力","时标"};
        static final String[][] VALUES={
            {"0","+1","−2","−1"},{"0","+1","−2","−1"},{"无","4","8","16"},
            {"0%","50%","75%","100%"},{"无","1/64","2/64","4/64"},{"¼×","½×","1×","2×"}
        };
        final int hud,config,spawn,group,cells,tool,gravity,item;
        final boolean editing,adjusting,paused,ropeSupport,attached;
        final int anchor;
        boolean hasAnchor() { return anchor>=0; }

        Sandbox(byte[] p) throws IOException {
            // 两个速度高字节的高四位拼成绳索状态。0xff 表示未设锚。
            ropeSupport=(p[4]&1)!=0;
            int rope=(p[11]&240)|((p[13]&255)>>4);
            if (!ropeSupport || rope==255) anchor=-1;
            else anchor=rope&127;
            if (hasAnchor() && ((anchor&15)>9 || (anchor>>4)>5))
                throw new IOException("锚点越界");
            attached=hasAnchor() && (rope&128)!=0;
            hud=word(p,8)&65535;
            config=((p[4]&240)<<4)|(p[20]&255);
            spawn=(p[6]&255)>>1;
            group=p[2]&15;
            cells=word(p,18)&65535;
            editing=(hud&32768)!=0;
            adjusting=(hud&16384)!=0;
            paused=(hud&12288)!=0;
            tool=(hud>>9)&7;
            gravity=(hud>>6)&7;
            item=(hud>>3)&7;
            if (tool>=TOOLS.length || gravity>=GRAVITY.length || item>=ITEMS.length ||
                (spawn&15)>=10 || (spawn>>4)>=6 || cells>=32768)
                throw new IOException("沙箱状态越界");
            for (int i=0;i<5;i++) if (((cells>>(3*i))&7)>5)
                throw new IOException("沙箱材质越界");
        }

        int update(int[] map,int received) {
            if (group>=12) return received;
            for (int i=0;i<5;i++) map[group*5+i]=(cells>>(3*i))&7;
            return received | (1<<group);
        }

        String parameter(int index) {
            return ITEMS[index]+" "+VALUES[index][(config>>(2*index))&3];
        }
        String state() {
            if (adjusting) return "沙箱调参";
            if (editing) return "沙箱编辑";
            if (paused) return "沙箱暂停";
            return "沙箱运行";
        }
    }

    String stateName() {
        if (box!=null) {
            if (calibrating) return "沙箱校准中";
            return box.state();
        }
        if (maze) return MAZE_STATE[status];
        return STATE[status];
    }
    boolean ranking() { return maze && status>=7 && status<=9; }
    String parameters() {
        String[] gain={"0.5","1","1.5","2"};
        String[] source={"Vx","Vy","X","Y"};
        if (box!=null) {
            String info="DAC "+source[(settings>>2)&3];
            if ((settings&2)!=0) info+=" · 静音";
            return box.parameter(0)+"   "+box.parameter(1)+"   "+info+"\n"+
                box.parameter(2)+"   "+box.parameter(3)+"   "+box.parameter(4)+"   "+box.parameter(5);
        }
        String text="灵敏度 ×"+gain[settings>>6]+"   摩擦 "+(4+4*((settings>>4)&3))
            +"   DAC "+source[(settings>>2)&3];
        if ((settings&2)!=0) text+="   静音";
        if ((landed&1)!=0) text+="   练习局";
        return text;
    }
    long updateMap(long map) {
        int shift=8*block;
        return (map & ~(255L<<shift)) | ((long)walls<<shift);
    }
    char tile(long map,int row,int col) {
        if (selection<3) return MazeMaps.LEVELS[selection][row].charAt(col);
        int index=10*row+col;
        if (index==0) return 'S';
        if (index==59) return 'G';
        if ((map & (1L<<index))!=0) return '#';
        return '.';
    }

    private Board(byte[] p) throws IOException {
        flags=p[3]&255;
        if ((flags&128)!=0) box=new Sandbox(p);
        else box=null;
        if (box!=null) settings=p[4]&15;
        else settings=p[19]&255;
        block=p[2]&7;
        walls=p[18]&255;
        y=p[7]&255;
        if (box!=null) {
            status=0;
            x=word(p,5)&511;
            ax=0;
            ay=0;
            selection=0;
            landed=0;
        } else {
            status=p[4]&255;
            x=word(p,5);
            ax=p[8];
            ay=p[9];
            selection=(p[20]&255)>>3;
            landed=p[20]&7;
        }
        if (box!=null && box.ropeSupport) {
            vx=signed12(word(p,10));
            vy=signed12(word(p,12));
        } else {
            vx=word(p,10);
            vy=word(p,12);
        }
        for (int i=0; i<3; i++) {
            height[i] = p[14+i]&255;
            steps[i] = p[17+i]&255;
        }
        trial = (flags&1)!=0;
        if (trial && p[9]==-128) {
            kind=p[8]&255;
            if (kind>3) throw new IOException("未知实验类型");
        } else kind=-1;
        started = (flags&2)!=0;
        phone = (flags&4)!=0;
        demo = (flags&8)!=0;
        offline = (flags&16)!=0;
        calibrating = (flags&32)!=0;
        maze=(flags&64)!=0;
        if (maze || box!=null) {
            int packed=(word(p,14)&65535) | (word(p,16)<<16);
            centiseconds=decimal(packed,5);
            impacts=decimal(packed>>>20,3);
        } else {
            centiseconds=0;
            impacts=0;
        }
        if ((box!=null && (trial || maze)) || (maze && trial) || status>=STATE.length || selection>3 || (!maze && selection==3) || x<0 || x>=320 || y>=240)
            throw new IOException("状态字段越界");
    }

    private static int decimal(int packed,int digits) throws IOException {
        int total=0;
        for (int n=digits-1;n>=0;n--) {
            int d=(packed>>>(4*n))&15;
            if (d>9) throw new IOException("计数格式错误");
            total=total*10+d;
        }
        return total;
    }

    private static int signed12(int n) {
        return (n<<20)>>20;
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
