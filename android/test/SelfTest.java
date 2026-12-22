package cn.gravitylab.step;

import java.io.*;
import java.nio.file.*;
import java.util.*;

// 把 Questa 独立采到的串口回包送进应用实际使用的协议类。
public final class SelfTest {
    private static Board parse(byte[] p) throws IOException {
        p[21]=0;
        for(int i=0;i<21;i++) p[21]+=p[i];
        return Board.exchange(new DataInputStream(new ByteArrayInputStream(p)),
            new ByteArrayOutputStream(),Board.command(p[2],0,false,0,0));
    }
    public static void main(String[] args) throws Exception {
        List<String> lines=Files.readAllLines(Paths.get(args[0]));
        byte[] p=new byte[lines.size()];
        for(int i=0;i<p.length;i++) p[i]=(byte)Integer.parseInt(lines.get(i).trim(),16);
        byte[] cmd=Board.command(1,4,true,-32,16);
        byte[] expected={(byte)165,90,1,20,-32,16,4};
        if (!Arrays.equals(cmd,expected)) throw new AssertionError("request");
        ByteArrayOutputStream out=new ByteArrayOutputStream();
        InputStream chunks=new ByteArrayInputStream(p) {
            public synchronized int read(byte[] b,int offset,int len) {
                return super.read(b,offset,Math.min(2,len));
            }
        };
        Board b=Board.exchange(new DataInputStream(chunks),out,cmd);
        if (!Arrays.equals(out.toByteArray(),expected) || !b.phone || b.status!=12 ||
            b.x!=301 || b.y!=120 || b.ax!=-32 || b.ay!=16 || b.vx!=-384 || b.vy!=768 ||
            b.selection!=1 || b.landed!=3 || !Arrays.equals(b.steps,new int[]{101,163,247}) ||
            !Arrays.equals(b.height,new int[]{192,150,90})) throw new AssertionError("reply");
        for (int i=0;i<p.length;i++) {
            p[i]^=1;
            try {
                Board.exchange(new DataInputStream(new ByteArrayInputStream(p)),out,cmd);
                throw new AssertionError("bad data");
            } catch (IOException good) { }
            p[i]^=1;
        }
        List<String> record=Files.readAllLines(Paths.get(args[0]).resolveSibling("maze_frame.hex"));
        for(int i=0;i<22;i++) p[i]=(byte)Integer.parseInt(record.get(i).trim(),16);
        Board maze=Board.exchange(new DataInputStream(new ByteArrayInputStream(p)),out,cmd);
        if(!maze.maze || maze.trial || maze.status!=15 || maze.selection!=1 ||
            maze.centiseconds!=4628 || maze.impacts!=12) throw new AssertionError("maze");
        p[20]=24;
        p[4]=6;
        p[18]=2;
        p[19]=(byte)0xff;
        p[21]=0;
        for(int i=0;i<21;i++) p[21]+=p[i];
        Board custom=Board.exchange(new DataInputStream(new ByteArrayInputStream(p)),out,cmd);
        long walls=custom.updateMap(0);
        if (custom.tile(walls,0,9)!='#' || custom.tile(walls,5,9)!='G' ||
            !custom.stateName().equals("编辑地图") || !custom.parameters().contains("静音") ||
            Board.command(11,37,true,0,0)[6]!=63) throw new AssertionError("custom map");
        for(String[] rows:MazeMaps.LEVELS) {
            if(rows.length!=6 || rows[0].charAt(0)!='S' || rows[5].charAt(9)!='G')
                throw new AssertionError("map");
            for (String row:rows) if(row.length()!=10) throw new AssertionError("width");
        }
        List<String> sandbox=Files.readAllLines(Paths.get(args[0]).resolveSibling("sandbox_frame.hex"));
        for (int i=0;i<22;i++) p[i]=(byte)Integer.parseInt(sandbox.get(i).trim(),16);
        Board box=Board.exchange(new DataInputStream(new ByteArrayInputStream(p)),out,cmd);
        if (box.box==null || !box.box.editing || box.box.tool!=1 || box.box.item!=2 ||
            box.box.spawn!=36 || box.box.config!=0x840 || box.x!=301 || box.y!=120 ||
            box.impacts!=12 || box.centiseconds!=4628 || !box.stateName().equals("沙箱编辑"))
            throw new AssertionError("sandbox frame");
        if (!box.box.ropeSupport || box.box.anchor!=18 || !box.box.attached ||
            box.vx!=-384 || box.vy!=768) throw new AssertionError("rope and signed velocity");
        byte[] rope=p.clone();
        rope[11]&=127;
        Board cut=parse(rope);
        if (cut.box.attached || cut.box.anchor!=18 || cut.vx!=-384) throw new AssertionError("cut");
        rope[11]|=240; rope[13]|=240;
        if (parse(rope).box.hasAnchor()) throw new AssertionError("no anchor");
        rope[4]&=254; rope[13]&=15;
        Board old=parse(rope);
        if (old.box.ropeSupport || old.vx!=-384 || old.vy!=768) throw new AssertionError("legacy");
        if ((Board.command(4,41,true,0,0)[3]&255)!=57 ||
            Board.command(5,38,false,0,0)[3]!=38 || Board.command(6,40,false,0,0)[3]!=40)
            throw new AssertionError("K9 K6 K8");
        List<String> frames=Files.readAllLines(Paths.get(args[0]).resolveSibling("trial_frames.hex"));
        if (frames.size()!=88) throw new AssertionError("trial frame count");
        for(int k=0;k<4;k++) {
            byte[] trial=new byte[22];
            for(int j=0;j<22;j++) trial[j]=(byte)Integer.parseInt(frames.get(22*k+j).trim(),16);
            Board t=Board.exchange(new DataInputStream(new ByteArrayInputStream(trial)),out,cmd);
            if(!t.trial || t.kind!=k || t.periodic()!=(k%2==1) || t.height[0]!=192 ||
               t.steps[2]!=247 || Math.abs(t.angle(0)-Math.toRadians(15))>0.0001)
                throw new AssertionError("trial kind");
            trial[14]=(byte)136;
            if (Math.abs(parse(trial).angle(0)+Math.toRadians(15))>0.0001)
                throw new AssertionError("half cycle");
            trial[9]=0;
            if (parse(trial).kind!=-1) throw new AssertionError("legacy experiment");
        }
        int[] cells=new int[60];
        int mask=0;
        for (int i=0;i<16;i++) {
            p[2]=(byte)i;
            p[21]=0;
            for (int j=0;j<21;j++) p[21]+=p[j];
            Board part=Board.exchange(new DataInputStream(new ByteArrayInputStream(p)),out,Board.command(i,0,false,0,0));
            mask=part.box.update(cells,mask);
        }
        if (mask!=4095) throw new AssertionError("sandbox incomplete");
        for (int i=0;i<60;i++) if (cells[i]!=i%5+1) throw new AssertionError("sandbox tile");
        p[9]=16;
        p[21]=0;
        for (int i=0;i<21;i++) p[21]+=p[i];
        Board paused=Board.exchange(new DataInputStream(new ByteArrayInputStream(p)),out,Board.command(15,0,false,0,0));
        if (!paused.box.paused || paused.box.editing) throw new AssertionError("sandbox pause");
        Tilt t=new Tilt();
        t.sample(-4.903325f,9.81f,0,0,false,1000000000L);
        if(t.ax!=32 || t.ay!=64) throw new AssertionError("portrait");
        t=new Tilt();
        t.sample(9.81f,0,0,1,true,1000000000L);
        if(t.ax!=0 || t.ay!=64) throw new AssertionError("rotation");
        t=new Tilt();
        t.sample(0.15f,-0.2f,0,0,false,1000000000L);
        if(t.ax!=0 || t.ay!=0) throw new AssertionError("dead zone");
        t=new Tilt();
        t.sample(0,0,9.81f,0,false,1000000000L);
        t.gyro(0,2,0,1000000000L);
        t.gyro(0,2,0,1050000000L);
        t.sample(0,0,9.81f,0,false,1050000000L);
        if(t.ax<5 || t.ay!=0) throw new AssertionError("gyro direction");
        for(int i=0;i<100;i++) t.sample(0,0,9.81f,0,false,1070000000L+20000000L*i);
        if(t.ax!=0 || t.ay!=0) throw new AssertionError("drift");
        System.out.println("PASS Android command, UART snapshot, split reads, 22 damaged frames, tilt, gyro, drift correction, maze telemetry, sandbox UART, pause, 60 tiles, four trials, rope, sign extension and legacy frames");
    }
}

