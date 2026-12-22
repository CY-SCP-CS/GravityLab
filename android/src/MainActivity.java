package cn.gravitylab.step;

import android.app.Activity;
import android.content.Context;
import android.content.Intent;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.hardware.*;
import android.net.ConnectivityManager;
import android.os.Bundle;
import android.os.SystemClock;
import android.provider.Settings;
import android.view.*;
import android.widget.*;
import static cn.gravitylab.step.LabPanel.*;

public final class MainActivity extends Activity implements SensorEventListener, Channel.Listener {
    private LinearLayout root;
    private TextView link, state, note, parameters;
    private LinearLayout history, tune, maps, sandboxBar, ropeBar, trialBar;
    private Button tie,cut,nextTrial;
    private Button enterBox,boxMode,boxAction,boxPause;
    private Button back,forward,parameter,edit,accept,speaker;
    private Button connect, control, wifi;
    private final Button[] keys = new Button[4];
    private LabPanel panel;
    private SensorManager sensors;
    private Sensor sensor,gyro;
    private boolean fallback,gyroReady,lastArmed,lastAvailable;
    private Tilt tilt;
    private long lastSample;
    private Channel channel;
    private Board board;
    private static final int WRAP=-2, FILL=-1;

    private int dp(int value) {
        return Math.round(value*getResources().getDisplayMetrics().density);
    }

    private LinearLayout row(int gap) {
        LinearLayout line=new LinearLayout(this);
        line.setOrientation(LinearLayout.HORIZONTAL);
        line.setGravity(Gravity.CENTER_VERTICAL);
        LinearLayout.LayoutParams p=new LinearLayout.LayoutParams(FILL,WRAP);
        p.topMargin=dp(gap);
        root.addView(line,p);
        return line;
    }
    private TextView label(LinearLayout line,String value,int size,int color,float weight) {
        TextView t=new TextView(this);
        t.setText(value);
        t.setTextSize(size);
        t.setTextColor(color);
        t.setIncludeFontPadding(false);
        line.addView(t,new LinearLayout.LayoutParams(0,WRAP,weight));
        return t;
    }
    private void paint(Button b,int color,int fg) {
        if (Integer.valueOf(color).equals(b.getTag())) return;
        b.setTag(color);
        GradientDrawable shape=new GradientDrawable();
        shape.setColor(color);
        shape.setCornerRadius(dp(12));
        b.setBackground(shape);
        b.setTextColor(fg);
    }
    private Button button(LinearLayout line,String name,final int key) {
        Button b=new Button(this);
        b.setText(name);
        b.setAllCaps(false);
        b.setTextSize(14);
        b.setTypeface(Typeface.DEFAULT_BOLD);
        b.setPadding(dp(2),dp(7),dp(2),dp(7));
        b.setMinHeight(dp(50));
        paint(b,EDGE,WHITE);
        LinearLayout.LayoutParams p=new LinearLayout.LayoutParams(0,WRAP,1);
        if (line.getChildCount()>0) p.leftMargin=dp(7);
        line.addView(b,p);
        b.setOnClickListener(new View.OnClickListener(){
            @Override public void onClick(View v) { action(key); }
        });
        return b;
    }
    private void action(int key) {
        if (key==-1) {
            startActivity(new Intent(Settings.ACTION_WIFI_SETTINGS));
        } else if (key==-2) {
            if (channel==null) {
                channel=new Channel((ConnectivityManager)getSystemService(Context.CONNECTIVITY_SERVICE),this);
                render(null,"正在连接…");
                channel.start();
            } else disconnect();
        } else if (channel!=null && board!=null) {
            if (key==0) {
                boolean armed=channel.toggle();
                if (armed) toast("保持自然握姿，按 K1 校准");
                else toast("已关闭手机倾斜");
            } else {
                channel.press(key);
                if (key==1 && board.phone) toast("已发送手机调平指令");
            }
        }
    }
    private void toast(String s) { Toast.makeText(this,s,Toast.LENGTH_SHORT).show(); }

    @Override protected void onCreate(Bundle saved) {
        super.onCreate(saved);
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        getWindow().setStatusBarColor(BG);
        getWindow().setNavigationBarColor(BG);
        sensors=(SensorManager)getSystemService(SENSOR_SERVICE);
        gyro=sensors.getDefaultSensor(Sensor.TYPE_GYROSCOPE);
        sensor=sensors.getDefaultSensor(Sensor.TYPE_GRAVITY);
        if (sensor==null) {
            sensor=sensors.getDefaultSensor(Sensor.TYPE_ACCELEROMETER);
            fallback=true;
        }
        ScrollView scroll=new ScrollView(this);
        scroll.setBackgroundColor(BG);
        scroll.setFillViewport(true);
        scroll.setOnApplyWindowInsetsListener(new View.OnApplyWindowInsetsListener(){
            @Override public WindowInsets onApplyWindowInsets(View v,WindowInsets w) {
                if (android.os.Build.VERSION.SDK_INT>=35)
                    v.setPadding(w.getSystemWindowInsetLeft(),w.getSystemWindowInsetTop(),
                                 w.getSystemWindowInsetRight(),w.getSystemWindowInsetBottom());
                return w;
            }
        });
        root=new LinearLayout(this);
        root.setOrientation(LinearLayout.VERTICAL);
        root.setPadding(dp(16),dp(18),dp(16),dp(24));
        scroll.addView(root,new ScrollView.LayoutParams(FILL,WRAP));
        LinearLayout title=row(0);
        label(title,"GravityLab",23,WHITE,1).setTypeface(Typeface.DEFAULT_BOLD);
        link=label(title,"",13,MINT,1.12f);
        link.setGravity(Gravity.END);
        state=label(row(7),"",14,SOFT,1);
        panel=new LabPanel(this);
        LinearLayout.LayoutParams box=new LinearLayout.LayoutParams(FILL,WRAP);
        box.topMargin=dp(14);
        root.addView(panel,box);
        control=button(row(13),"开启手机倾斜",0);
        LinearLayout pad=row(9);
        for (int i=0;i<4;i++) keys[i]=button(pad,"",1<<i);
        trialBar=row(8);
        nextTrial=button(trialBar,"K9  切换实验",41);
        sandboxBar=row(8);
        enterBox=button(sandboxBar,"K9  物理沙箱",41);
        boxAction=button(sandboxBar,"K7  放置",39);
        boxPause=button(sandboxBar,"K5  暂停",37);
        boxMode=button(sandboxBar,"K12  调参",44);
        ropeBar=row(8);
        tie=button(ropeBar,"K6  设锚",38);
        cut=button(ropeBar,"K8  删除锚点",40);
        history=row(8);
        button(history,"K5\n暂停",37);
        button(history,"K6\n回溯",38);
        accept=button(history,"K7\n继续",39);
        button(history,"K8\n回放",40);
        tune=row(8);
        back=button(tune,"减小",42);
        forward=button(tune,"增大",43);
        parameter=button(tune,"切换参数",47);
        maps=row(8);
        edit=button(maps,"编辑",41);
        button(maps,"排行榜",44);
        button(maps,"DAC",45);
        speaker=button(maps,"声音",46);
        parameters=label(row(7),"",12,MINT,1);
        note=label(row(14),"",13,SOFT,1);
        note.setLineSpacing(dp(3),1);
        LinearLayout options=row(12);
        wifi=button(options,"Wi-Fi 设置",-1);
        connect=button(options,"连接开发板",-2);
        setContentView(scroll);
        render(null,"未连接");
    }

    private void enable(Button b,boolean enabled) {
        b.setEnabled(enabled);
        if (enabled) b.setAlpha(1f);
        else b.setAlpha(0.42f);
    }
    private void showButton(Button button,boolean visible) {
        if (visible) button.setVisibility(View.VISIBLE);
        else button.setVisibility(View.GONE);
    }

    private void sandboxKeys(Board b) {
        sandboxBar.setVisibility(View.VISIBLE);
        Board.Sandbox s=b.box;
        enterBox.setText("K9  物理沙箱");
        enable(enterBox,!b.calibrating);
        showButton(boxMode,s!=null && s.editing);
        showButton(boxPause,s!=null && !s.editing);
        showButton(boxAction,s!=null && ((s.editing && !s.adjusting) || s.paused));
        if (s==null) return;
        if (s.ropeSupport) {
            ropeBar.setVisibility(View.VISIBLE);
            if (s.editing) {
                if (s.hasAnchor()) tie.setText("K6  移锚");
                else tie.setText("K6  设锚");
                cut.setText("K8  删除锚点");
                enable(tie,(b.x>>5)!=(s.spawn&15) || ((b.y-24)>>5)!=(s.spawn>>4));
                enable(cut,s.hasAnchor());
            } else {
                tie.setText("K6  重新牵线");
                cut.setText("K8  剪线");
                enable(tie,s.hasAnchor() && !s.attached);
                enable(cut,s.attached);
            }
        }
        tune.setVisibility(View.VISIBLE);
        parameters.setVisibility(View.VISIBLE);
        parameters.setText(b.parameters());
        enterBox.setText("K9  编辑");
        boxPause.setText("K5  暂停");
        if (s.paused) boxPause.setText("K5  继续");
        boxAction.setText("K7  单步");
        back.setText("上一档");
        forward.setText("下一档");
        parameter.setText("K15  切项");
        showButton(parameter,!s.editing || s.adjusting);
        if (s.editing) {
            enterBox.setText("K9  运行");
            boxAction.setText("K7  放置");
            boxMode.setText("K12  调参");
            if (s.adjusting) boxMode.setText("K12  选格");
            else {
                back.setText("K10  上一格");
                forward.setText("K11  下一格");
            }
        }
    }

    private void render(Board b,String info) {
        boolean same=board!=null && b!=null && board.flags==b.flags && board.status==b.status &&
            board.selection==b.selection && board.landed==b.landed && board.settings==b.settings;
        if (same) same=board.kind==b.kind;
        if (same && b.box!=null) same=board.box.hud==b.box.hud && board.box.config==b.box.config &&
            board.box.anchor==b.box.anchor && board.box.attached==b.box.attached &&
            (!b.box.editing || (board.x==b.x && board.y==b.y && board.box.spawn==b.box.spawn));
        board=b;
        panel.present(b);
        boolean online=b!=null;
        boolean trial=online && b.trial;
        boolean hasSample=lastSample>0 && SystemClock.elapsedRealtime()-lastSample<350;
        boolean armed=channel!=null && channel.enabled();
        if (channel==null) connect.setText("连接开发板");
        else connect.setText("断开连接");
        if (!online) {
            link.setText(info);
            link.setTextColor(ORANGE);
            state.setText("先连热点，再点下方「连接开发板」");
            note.setText("① 在 Wi-Fi 设置中选择 GravityLab-08\n② 输入 GL8n7Q4m29，选择保持连接\n③ 返回应用，连接开发板后可开启手机倾斜");
            paint(connect,MINT,BG);
        } else {
            link.setText("● 已连接   "+info);
            link.setTextColor(MINT);
            // 仅数据更新时只重绘画布和延迟，避免每帧重建按键。
            if (same && lastArmed==armed && lastAvailable==hasSample) return;
            lastArmed=armed;
            lastAvailable=hasSample;
            String source="板载传感器";
            if (b.offline) source="板载传感器离线";
            if (b.phone) source="手机倾斜";
            if (b.phone && gyroReady) source="手机倾斜 · 陀螺仪";
            if (b.demo) source="SW4 拨码";
            state.setText(source+"   /   "+b.stateName());
            paint(connect,EDGE,WHITE);
            if (b.box!=null) {
                if (!b.box.ropeSupport) note.setText("当前固件没有绳索回传。请加载配套 SOF 后再设锚或剪线。\nK9 切换编辑与运行，K3 退出。");
                else if (b.box.adjusting) note.setText("K15 切换参数，上一档或下一档修改数值。K12 返回选格。");
                else if (b.box.editing) note.setText("K4 换工具，K7 放置。K6 在光标格设锚，避开金框起点。\nK8 删锚，K9 运行。沙箱地图仅在本次通电期间保留。");
                else if (b.box.hasAnchor()) note.setText("K8 剪线，K6 按当前距离重连，绳长至少 8 像素。\nK2 恢复初始绳长，K5 暂停后可按 K7 单步。");
                else note.setText("K4 切换重力，固定重力时忽略倾斜。K2 重开后应用初速。\nK5 暂停后可按 K7 单步推进 0.01 秒。");
            }
            else if (trial && b.kind<0) note.setText("请加载配套 SOF 以识别四项实验。当前仅显示进度和读数。");
            else if (trial) note.setText("K2 同时释放三球，K4 切换数码管。K9 换项会清零。\nK3 进入迷宫。实验使用固定重力，不受倾斜影响。");
            else if (b.maze && b.status==6) note.setText("前后移选择格子，K7 切换墙。退出编辑后，按底板 K16 保存。");
            else if (b.maze && b.status==2) note.setText("每次回退或前进约 0.04 秒。K7 从当前位置继续，练习局不计入榜单。");
            else if (b.maze && b.ranking()) note.setText("再按排行榜切换名次，第三名之后返回游戏。底板 K16 保存全部成绩。");
            else if (b.maze && b.status==12) note.setText("EEPROM 读写或校验失败。请检查底板，未保存的数据断电将丢失。");
            else if (b.maze && b.status==15 && (b.landed&1)!=0) note.setText("练习通关！回溯或回放的成绩不入榜，K2 可重新挑战。");
            else if (b.maze && b.status==15) note.setText("通关！成绩已锁定。按 K4 挑战下一关，按 K2 重来。");
            else if (b.maze && b.status==14) note.setText("踩中陷阱，已回到起点。时间和碰撞次数保留。");
            else if (b.maze && b.demo) note.setText("SW3 换轴，SW1 正向，SW2 负向。关闭 SW4 可用手机。");
            else if (b.maze) note.setText("K5 暂停或继续，K6 回溯，K8 回放。第 4 关可编辑。\n底板 K16 保存地图和榜单，K3 返回实时模式。");
            else if (b.demo) note.setText("SW4 正在接管运动。关闭 SW4 后可用手机倾斜。");
            else if (armed) note.setText("自然握住手机，按 K1 设定水平零点。\n向右或向下压低手机，观察小球与加速度变化。");
            else if (!hasSample) note.setText("暂未收到手机传感器读数，仍可查看开发板和操作按键。");
            else note.setText("当前使用底板输入。开启手机倾斜后按 K1 调平。\n曲线显示最近 100 次采样，青色为 X，蓝色为 Y。");
        }
        if (armed) control.setText("关闭手机倾斜");
        else control.setText("开启手机倾斜");
        if (armed) paint(control,BLUE,BG);
        else paint(control,MINT,BG);
        enable(control,online && !b.demo && !b.calibrating && (armed || (!trial && hasSample)));
        int visible=View.GONE;
        if (online && b.maze) visible=View.VISIBLE;
        trialBar.setVisibility(View.GONE);
        ropeBar.setVisibility(View.GONE);
        sandboxBar.setVisibility(View.GONE);
        if (trial && b.kind>=0) {
            trialBar.setVisibility(View.VISIBLE);
            nextTrial.setText("K9  下一项  ·  "+Board.EXPERIMENT[(b.kind+1)%4]);
        }
        showButton(control,!trial || armed);
        history.setVisibility(visible);
        tune.setVisibility(visible);
        maps.setVisibility(visible);
        parameters.setVisibility(visible);
        if (online && b.maze) {
            boolean editing=b.status==6, seek=b.status==2;
            showButton(parameter,true);
            enable(edit,b.selection==3);
            edit.setText("编辑");
            accept.setText("K7\n继续");
            back.setText("减小");
            forward.setText("增大");
            parameter.setText("调灵敏度");
            if ((b.settings&1)!=0) parameter.setText("调摩擦");
            if (editing) {
                edit.setText("退出编辑");
                accept.setText("K7\n切墙");
                back.setText("上一格");
                forward.setText("下一格");
            }
            if (seek) {
                back.setText("回退");
                forward.setText("前进");
            }
            speaker.setText("静音");
            if ((b.settings&2)!=0) speaker.setText("开声音");
            parameters.setText(b.parameters());
        }
        if (online && !trial && !b.maze) sandboxKeys(b);
        String one="校准",two="回中",three="实验",four="—";
        if (trial) {
            one="—";
            two="起跑";
            if (b.started) two="重跑";
            three="迷宫";
            four="选星球";
        } else if (online && b.phone) one="调平";
        else if (online && b.demo) one="—";
        if (online && b.maze) {
            two="重来";
            three="实时";
            four="换关";
        }
        if (online && b.box!=null) {
            two="重开";
            three="退出";
            four="重力";
            if (b.box.editing) {
                two="—";
                four="工具";
            }
        }
        String[] text={one,two,three,four};
        for (int i=0;i<4;i++) {
            keys[i].setText("K"+(i+1)+"\n"+text[i]);
            enable(keys[i],online && !b.calibrating && !"—".equals(text[i]));
        }
    }

    @Override public void show(final Channel sender,final Board frame,final String info) {
        runOnUiThread(new Runnable(){
            @Override public void run() {
                if (channel==sender) render(frame,info);
            }
        });
    }
    private void disconnect() {
        if (channel!=null) channel.stopLink();
        channel=null;
        render(null,"未连接");
    }
    @Override protected void onResume() {
        super.onResume();
        tilt=new Tilt();
        lastSample=0;
        panel.reading(0,0,false);
        gyroReady=gyro!=null && sensor!=null && sensors.registerListener(this,gyro,SensorManager.SENSOR_DELAY_GAME);
        if (sensor!=null) sensors.registerListener(this,sensor,SensorManager.SENSOR_DELAY_GAME);
    }
    @Override protected void onPause() {
        sensors.unregisterListener(this);
        disconnect();
        super.onPause();
    }
    @Override public void onAccuracyChanged(Sensor s,int accuracy) { }
    @Override public void onSensorChanged(SensorEvent e) {
        if (e.sensor==gyro) {
            tilt.gyro(e.values[0],e.values[1],e.values[2],e.timestamp);
            return;
        }
        int rotation=getWindowManager().getDefaultDisplay().getRotation();
        tilt.sample(e.values[0],e.values[1],e.values[2],rotation,fallback,e.timestamp);
        lastSample=e.timestamp/1000000L;
        panel.reading(tilt.ax,tilt.ay,true);
        if (channel!=null) channel.tilt(tilt.ax,tilt.ay,lastSample);
    }
}


