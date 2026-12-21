package cn.gravitylab.step;

import android.net.ConnectivityManager;
import android.net.LinkAddress;
import android.net.LinkProperties;
import android.net.Network;
import android.net.NetworkCapabilities;
import android.os.SystemClock;
import java.io.DataInputStream;
import java.io.IOException;
import java.io.OutputStream;
import java.net.InetSocketAddress;
import java.net.Socket;
import java.util.ArrayDeque;

// 一个请求只等一个应答。每次重新连接都默认只看，断线的按键不重发。
final class Channel extends Thread {
    interface Listener {
        void show(Channel sender, Board board, String info);
    }
    private final ConnectivityManager manager;
    private final Listener listener;
    private final ArrayDeque<Integer> queue = new ArrayDeque<>();
    private volatile boolean running=true;
    private volatile Socket socket;
    private boolean armed;
    private long stamp;
    private int ax,ay,number;

    Channel(ConnectivityManager manager, Listener listener) {
        super("GravityLab WiFi");
        this.manager=manager;
        this.listener=listener;
    }
    synchronized void tilt(int x,int y,long time) {
        ax=x;
        ay=y;
        stamp=time;
    }
    synchronized boolean toggle() {
        armed=!armed && fresh();
        return armed;
    }
    private boolean fresh() {
        return stamp>0 && SystemClock.elapsedRealtime()-stamp<350;
    }
    synchronized boolean enabled() {
        return armed;
    }
    synchronized void press(int key) {
        if (queue.size()<6) queue.add(key);
    }
    private synchronized byte[] next() {
        int key=0;
        if (!queue.isEmpty()) key=queue.removeFirst();
        if (!fresh()) armed=false;
        number=(number+1)&255;
        return Board.command(number,key,armed,ax,ay);
    }
    private synchronized void resetControls() {
        queue.clear();
        armed=false;
    }

    // 无互联网的热点上，系统默认网络可能是蜂窝网络。仅绑定目标网段的 Wi-Fi。
    private Network findWifi() {
        for (Network net:manager.getAllNetworks()) {
            NetworkCapabilities caps=manager.getNetworkCapabilities(net);
            LinkProperties link=manager.getLinkProperties(net);
            if (caps==null || link==null || !caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI)) continue;
            for (LinkAddress a:link.getLinkAddresses()) {
                if (a.getAddress().getHostAddress().startsWith("192.168.4.")) return net;
            }
        }
        return null;
    }

    void stopLink() {
        running=false;
        interrupt();
        Socket current=socket;
        if (current!=null) {
            try { current.close(); } catch (IOException ignored) { }
        }
    }

    @Override public void run() {
        while (running) {
            String reason="连接中断，正在重试";
            try (Socket s=new Socket()) {
                socket=s;
                Network net=findWifi();
                if (net==null) throw new IOException("请连接 GravityLab-08");
                net.bindSocket(s);
                s.connect(new InetSocketAddress("192.168.4.1",8765),1200);
                s.setTcpNoDelay(true);
                s.setSoTimeout(800);
                DataInputStream in=new DataInputStream(s.getInputStream());
                OutputStream out=s.getOutputStream();
                long last=SystemClock.elapsedRealtime();
                while (running) {
                    long start=SystemClock.elapsedRealtime();
                    Board frame=Board.exchange(in,out,next());
                    long now=SystemClock.elapsedRealtime();
                    if (now-last>400 || frame.demo) resetTilt();
                    last=now;
                    listener.show(this,frame,(now-start)+" ms");
                    long wait=40-(now-start);
                    if (wait>0) Thread.sleep(wait);
                }
            } catch (InterruptedException stop) {
                return;
            } catch (SecurityException denied) {
                reason="请允许应用访问本地网络";
            } catch (IOException failure) {
                reason="等待开发板应答";
                if ("请连接 GravityLab-08".equals(failure.getMessage())) reason=failure.getMessage();
            } finally {
                socket=null;
                resetControls();
            }
            if (!running) return;
            listener.show(this,null,reason);
            try { Thread.sleep(1000); } catch (InterruptedException stop) { return; }
        }
    }
    private synchronized void resetTilt() { armed=false; }
}
