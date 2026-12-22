package cn.gravitylab.step;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.Typeface;
import android.view.View;
import java.util.Locale;

// 画面只使用 FPGA 的结果。未连接时单独显示手机水平仪。
final class LabPanel extends View {
    static final int BG=0xff081321, PANEL=0xff102136, EDGE=0xff25435c,
        SOFT=0xffabc3da, WHITE=0xfff4faff, MINT=0xff38f2cd,
        BLUE=0xff70beff, ORANGE=0xffffa060, LILAC=0xffc2aaff;
    private static final int[] COLORS={MINT,ORANGE,LILAC};
    static final String[] NAMES={"地球","火星","月球"};
    private static final String[] G={"100%","38%","17%"};
    private final Paint ink=new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Path path=new Path();
    private final Board[] past=new Board[100];
    private int head,count,phoneX,phoneY;
    private Board board;
    private boolean hasTilt;

    LabPanel(Context c) {
        super(c);
        setContentDescription("重力实验画面");
    }

    void reading(int x,int y,boolean available) {
        phoneX=x;
        phoneY=y;
        hasTilt=available;
        if (board==null) invalidate();
    }

    private final int[] materials=new int[60];
    private int groups;
    private static final int[] SURFACES={BG,0xff525d5a,0xff00b6e0,0xff934521,0xff923076,0xff006a3a};
    private static final String[] SYMBOLS={"","墙","冰","泥","↑","→"};
    private long custom;
    private int received;
    void present(Board next) {
        if (next==null || next.box==null) groups=0;
        else groups=next.box.update(materials,groups);
        if (next==null || !next.maze) {
            custom=0;
            received=0;
        } else {
            custom=next.updateMap(custom);
            received|=1<<next.block;
        }
        if (next==null || board==null || (board.box==null)!=(next.box==null) || board.trial!=next.trial || board.maze!=next.maze ||
            board.phone!=next.phone || board.demo!=next.demo ||
            (next.status==6 && board.status!=6)) count=0;
        board=next;
        if (next!=null) {
            past[head]=next;
            head=(head+1)%past.length;
            count=Math.min(count+1,past.length);
        }
        invalidate();
    }

    @Override protected void onMeasure(int w,int h) {
        int width=MeasureSpec.getSize(w);
        setMeasuredDimension(width,Math.round(width*364f/340f));
    }

    private void text(Canvas c,String s,float x,float y,int size,int color,Paint.Align align) {
        ink.setStyle(Paint.Style.FILL);
        ink.setColor(color);
        ink.setTypeface(Typeface.DEFAULT_BOLD);
        ink.setTextAlign(align);
        ink.setTextSize(size);
        c.drawText(s,x,y,ink);
    }
    private void mid(Canvas c,String s,float x,float y,int size,int color) {
        text(c,s,x,y,size,color,Paint.Align.CENTER);
    }
    private void line(Canvas c,float x,float y,float u,float v,int color,float w) {
        ink.setStrokeWidth(w);
        ink.setColor(color);
        c.drawLine(x,y,u,v,ink);
    }
    private void box(Canvas c,float l,float t,float r,float b,int color) {
        ink.setStyle(Paint.Style.FILL);
        ink.setColor(color);
        c.drawRoundRect(l,t,r,b,10,10,ink);
    }
    private void dot(Canvas c,float x,float y,float r,int color) {
        ink.setStyle(Paint.Style.FILL);
        ink.setColor(color);
        c.drawCircle(x,y,r,ink);
    }
    private void ball(Canvas c,float x,float y,int color) {
        dot(c,x,y,15,(color&0xffffff)|0x22000000);
        dot(c,x,y,8,color);
        dot(c,x-2.5f,y-3,2.2f,WHITE);
    }
    @Override protected void onDraw(Canvas c) {
        super.onDraw(c);
        c.save();
        float scale=getWidth()/340f;
        c.scale(scale,scale);
        box(c,0,0,340,364,PANEL);
        if (board==null) level(c);
        else if (board.box!=null) sandbox(c);
        else if (board.maze) challenge(c);
        else if (board.trial) experiment(c);
        else live(c);
        c.restore();
    }

    private void sandbox(Canvas c) {
        Board.Sandbox s=board.box;
        String title="物理沙箱  /  "+Board.Sandbox.GRAVITY[s.gravity];
        text(c,title,14,28,16,WHITE,Paint.Align.LEFT);
        String status=s.state();
        if (board.calibrating) status="校准中";
        text(c,status,325,28,14,MINT,Paint.Align.RIGHT);
        box(c,10,44,330,236,BG);
        for (int i=0;i<60;i++) {
            int col=i%10,row=i/10,x=10+32*col,y=44+32*row;
            int tile=materials[i];
            if ((groups&(1<<(i/5)))==0) tile=0;
            ink.setStyle(Paint.Style.FILL);
            ink.setColor(SURFACES[tile]);
            c.drawRect(x,y,x+32,y+32,ink);
            ink.setStyle(Paint.Style.STROKE);
            ink.setStrokeWidth(1);
            ink.setColor(EDGE);
            c.drawRect(x,y,x+32,y+32,ink);
            if (s.spawn==row*16+col) {
                ink.setColor(0xffffc94c);
                ink.setStrokeWidth(2);
                c.drawRect(x+3,y+3,x+29,y+29,ink);
            }
            if (tile!=0) mid(c,SYMBOLS[tile],x+16,y+21,14,WHITE);
        }
        if (s.hasAnchor()) {
            float ax=26+32*(s.anchor&15), ay=60+32*(s.anchor>>4);
            float bx=10+board.x, by=20+board.y;
            // 编辑时球是光标，初始绳索应连接金色起点。
            if (s.editing) {
                bx=26+32*(s.spawn&15);
                by=60+32*(s.spawn>>4);
            }
            if (s.attached || s.editing) line(c,ax,ay,bx,by,0xffffd468,2);
            dot(c,ax,ay,6,ORANGE);
            dot(c,ax,ay,2,BG);
        }
        ball(c,10+board.x,20+board.y,MINT);
        // 光标正好压住锚点时，保留外圈作为设锚反馈。
        if (s.hasAnchor() && s.editing) {
            ink.setStyle(Paint.Style.STROKE);
            ink.setColor(ORANGE);
            ink.setStrokeWidth(2);
            c.drawCircle(26+32*(s.anchor&15),60+32*(s.anchor>>4),11,ink);
        }
        box(c,10,248,165,316,BG);
        box(c,175,248,330,316,BG);
        if (s.editing) {
            mid(c,"当前工具",87,269,12,SOFT);
            mid(c,Board.Sandbox.TOOLS[s.tool],87,299,19,MINT);
            mid(c,"光标位置",252,269,12,SOFT);
            mid(c,"第 "+((board.y-24)/32+1)+" 行  "+(board.x/32+1)+" 列",252,299,16,WHITE);
        } else {
            mid(c,"模拟时间",87,269,12,SOFT);
            mid(c,String.format(Locale.US,"%.2f s",board.centiseconds/100f),87,299,20,MINT);
            mid(c,"碰撞次数",252,269,12,SOFT);
            mid(c,Integer.toString(board.impacts),252,299,20,WHITE);
        }
        String info="金框为起点   ·   青色为光标";
        if (!s.editing || s.adjusting) info="正在调节   "+s.parameter(s.item);
        if (s.hasAnchor()) {
            if (s.editing && !s.adjusting) info="橙点为锚点   ·   金框为起点";
            else if (s.attached) info="已牵线   ·   "+s.parameter(s.item);
            else info="已剪线   ·   "+s.parameter(s.item);
        }
        if (groups!=4095) info="正在同步地图   "+Integer.bitCount(groups)+" / 12";
        mid(c,info,170,345,14,BLUE);
    }

    private void level(Canvas c) {
        text(c,"手机水平仪",16,28,16,WHITE,Paint.Align.LEFT);
        text(c,"本机预览",324,27,12,ORANGE,Paint.Align.RIGHT);
        box(c,10,42,330,282,BG);
        for (int r=25;r<=100;r+=25) {
            ink.setStyle(Paint.Style.STROKE);
            ink.setStrokeWidth(1);
            ink.setColor(EDGE);
            c.drawCircle(170,162,r,ink);
        }
        line(c,38,162,302,162,EDGE,1);
        line(c,170,52,170,272,EDGE,1);
        if (hasTilt) {
            float x=170+phoneX*1.54f, y=162+phoneY*1.54f;
            line(c,170,162,x,y,BLUE,2);
            ball(c,x,y,MINT);
            mid(c,"X   "+phoneX+"                 Y   "+phoneY,170,315,18,MINT);
            mid(c,"向右或向下压低手机，检查小球方向",170,343,13,SOFT);
        } else {
            mid(c,"等待手机传感器",170,315,16,WHITE);
            mid(c,"没有传感器也能查看开发板数据",170,343,13,SOFT);
        }
    }

    private Board ago(int n) { return past[(head-1-n+past.length)%past.length]; }

    private void graph(Canvas c,boolean horizontal,int color) {
        if (count<2) return;
        path.reset();
        for (int i=0;i<count;i++) {
            Board b=ago(i);
            int a=b.ay;
            if (horizontal) a=b.ax;
            float x=325-i*3.13f;
            float y=333-Math.max(-64,Math.min(64,a))*0.31f;
            if (i==0) path.moveTo(x,y);
            else path.lineTo(x,y);
        }
        ink.setStyle(Paint.Style.STROKE);
        ink.setStrokeWidth(1.6f);
        ink.setColor(color);
        c.drawPath(path,ink);
    }

    private void live(Canvas c) {
        text(c,"实时运动",14,24,16,WHITE,Paint.Align.LEFT);
        text(c,"X  "+board.x+"     Y  "+board.y,326,24,14,MINT,Paint.Align.RIGHT);
        box(c,10,35,330,275,BG);
        for(int i=30;i<330;i+=20) for(int j=55;j<275;j+=20) dot(c,i,j,1,EDGE);
        line(c,10,155,330,155,EDGE,1);
        line(c,170,35,170,275,EDGE,1);
        c.save();
        c.clipRect(10,35,330,275);
        for(int i=Math.min(32,count-1);i>0;i--) {
            Board a=ago(i), b=ago(i-1);
            if (Math.abs(a.x-b.x)>60 || Math.abs(a.y-b.y)>60) continue;
            int color=(MINT&0xffffff)|((205-i*6)<<24);
            line(c,10+a.x,35+a.y,10+b.x,35+b.y,color,3);
        }
        ball(c,10+board.x,35+board.y,MINT);
        c.restore();
        String speed=String.format(Locale.US,"速度 %.2f px/步",Math.hypot(board.vx,board.vy)/256);
        text(c,speed,14,298,12,WHITE,Paint.Align.LEFT);
        text(c,"加速度",151,298,11,SOFT,Paint.Align.LEFT);
        text(c,"X "+board.ax,206,298,12,MINT,Paint.Align.LEFT);
        text(c,"Y "+board.ay,275,298,12,BLUE,Paint.Align.LEFT);
        line(c,14,333,326,333,EDGE,1);
        graph(c,true,MINT);
        graph(c,false,BLUE);
    }

    // 地图按 1:1 坐标绘制。时间、碰撞数与球心都来自 FPGA。
    private void challenge(Canvas c) {
        int color=BLUE;
        if (board.status==14) color=0xffff6578;
        if (board.status==15) color=MINT;
        text(c,"迷宫  /  第 "+(board.selection+1)+" 关",15,28,17,WHITE,Paint.Align.LEFT);
        text(c,board.stateName(),325,27,14,color,Paint.Align.RIGHT);
        boolean syncing=board.selection==3 && received!=255;
        box(c,10,44,330,236,BG);
        for (int row=0;row<6;row++) {
            for (int col=0;col<10;col++) {
                int x=10+32*col, y=44+32*row;
                if (!syncing) drawTile(c,board.tile(custom,row,col),x,y);
            }
        }
        c.save();
        c.clipRect(10,44,330,236);
        if (syncing) mid(c,"正在同步地图",170,140,15,SOFT);
        else ball(c,10+board.x,20+board.y,MINT);
        c.restore();
        box(c,10,248,165,318,BG);
        box(c,175,248,330,318,BG);
        mid(c,"挑战用时",87,269,12,SOFT);
        String right="碰撞次数";
        if (board.ranking()) right="本关名次";
        mid(c,right,252,269,12,SOFT);
        String time=String.format(Locale.US,"%.2f s",board.centiseconds/100f);
        if (board.ranking() && board.centiseconds==0) time="暂无成绩";
        mid(c,time,87,300,22,MINT);
        mid(c,Integer.toString(board.impacts),252,300,22,WHITE);
        mid(c,"■  起点",55,345,13,BLUE);
        mid(c,"×  陷阱",170,345,13,0xffff6578);
        mid(c,"▦  终点",285,345,13,MINT);
    }

    private void drawTile(Canvas c,char tile,int x,int y) {
        switch (tile) {
            case '#':
                ink.setColor(0xff1c4054);
                ink.setStyle(Paint.Style.FILL);
                c.drawRoundRect(x+1,y+1,x+31,y+30,3,3,ink);
                line(c,x+4,y+2,x+28,y+2,0xff487590,1.5f);
                dot(c,x+6,y+6,1,0xff7494ac);
                break;
            case 'S':
                box(c,x+2,y+2,x+30,y+30,0xff133957);
                ink.setColor(BLUE);
                ink.setStyle(Paint.Style.STROKE);
                ink.setStrokeWidth(1.4f);
                c.drawRoundRect(x+3,y+3,x+29,y+29,6,6,ink);
                break;
            case '!':
                box(c,x+5,y+5,x+27,y+27,0xff551d31);
                line(c,x+8,y+8,x+24,y+24,0xffff6378,3);
                line(c,x+8,y+24,x+24,y+8,0xffff6378,3);
                break;
            case 'G':
                box(c,x,y,x+32,y+32,0xff104339);
                ink.setStyle(Paint.Style.FILL);
                ink.setColor(MINT);
                for (int i=0;i<5;i++) for (int j=0;j<5;j++) {
                    if ((i+j)%2==0) c.drawRect(x+6+i*4,y+6+j*4,x+10+i*4,y+10+j*4,ink);
                }
                break;
            default: dot(c,x+16,y+16,1,EDGE);
        }
    }

    // 三球的 80..192 表示路程或周期相位。成绩只采用板端停表值。
    private void apparatus(Canvas c,int i,int x,int color) {
        float t=(float)board.progress(i);
        switch (board.kind) {
            case 1: {
                // 三组弹簧振幅相同，平衡位置随 g 下移。
                int gravity=1468;
                if (i==1) gravity=558;
                if (i==2) gravity=242;
                float equilibrium=161+52f*gravity/1468;
                float y=equilibrium-21*(float)Math.cos(board.phase(i));
                for (int j=-4;j<5;j++) line(c,x+j*8,equilibrium,x+j*8+4,equilibrium,EDGE,1.5f);
                line(c,x-23,107,x+23,107,SOFT,2);
                path.reset();
                path.moveTo(x,107);
                path.lineTo(x,114);
                for (int n=1;n<=12;n++) {
                    int dx=9;
                    if (n%2==0) dx=-9;
                    path.lineTo(x+dx,114+(y-128)*n/13f);
                }
                path.lineTo(x,y-14);
                path.lineTo(x,y);
                ink.setStyle(Paint.Style.STROKE);
                ink.setStrokeWidth(1.7f);
                ink.setColor(color);
                c.drawPath(path,ink);
                ball(c,x,y,color);
                break;
            }
            case 2: {
                line(c,x-35,146,x+35,216,SOFT,2);
                line(c,x-35,146,x-35,216,EDGE,1.5f);
                line(c,x-35,216,x+35,216,EDGE,1.5f);
                mid(c,"45°",x-15,208,11,SOFT);
                ball(c,x-29+68*t,140+68*t,color);
                break;
            }
            case 3: {
                double a=board.angle(i);
                float u=x+116*(float)Math.sin(a),v=114+116*(float)Math.cos(a);
                line(c,x-18,109,x+18,109,SOFT,2);
                for (int y=122;y<229;y+=8) line(c,x,y,x,y+3,EDGE,1);
                ink.setStyle(Paint.Style.STROKE);
                ink.setStrokeWidth(1.5f);
                ink.setColor(EDGE);
                c.drawArc(x-116,-2,x+116,230,75,30,false,ink);
                line(c,x,114,u,v,color,1.8f);
                dot(c,x,114,4,WHITE);
                ball(c,u,v,color);
                break;
            }
            case 0:
                line(c,x,112,x,247,EDGE,1);
                for (int n=0;n<=8;n++) {
                    float yy=112+n*17;
                    line(c,x-34,yy,x-30,yy,EDGE,1);
                    line(c,x+30,yy,x+34,yy,EDGE,1);
                }
                line(c,x-30,257,x+30,257,color,1);
                ball(c,x,112+t*136,color);
                break;
            default:
                box(c,x-32,174,x+32,180,EDGE);
                box(c,x-32,174,x-32+64*t,180,color);
                mid(c,Math.round(100*t)+"%",x,159,16,color);
        }
    }

    private void experiment(Canvas c) {
        String title="三星球对比";
        if (board.kind>=0) title=Board.EXPERIMENT[board.kind];
        text(c,title,15,27,17,WHITE,Paint.Align.LEFT);
        text(c,board.stateName(),325,27,13,MINT,Paint.Align.RIGHT);
        String metric="用时";
        if (board.periodic()) metric="周期";
        if (board.kind<0) metric="读数";
        for (int i=0;i<3;i++) {
            int x=170+(1-i)*108;
            int color=COLORS[i];
            box(c,x-49,42,x+49,303,BG);
            if (i==board.selection) line(c,x-38,43,x+38,43,color,3);
            mid(c,NAMES[i],x,71,16,color);
            mid(c,G[i],x,92,12,SOFT);
            apparatus(c,i,x,color);
            String result="—";
            if ((board.landed&(1<<i))!=0)
                result=String.format(Locale.US,"%.2f s",board.steps[i]/100f);
            mid(c,result,x,287,17,color);
        }
        mid(c,"数码管  ·  "+NAMES[board.selection]+"  /  "+metric,170,328,14,WHITE);
        if (board.kind>=0) mid(c,Board.HINT[board.kind],170,350,11,SOFT);
        else mid(c,"旧固件未回传实验类型，请查看底板屏幕",170,350,11,ORANGE);
    }
}
