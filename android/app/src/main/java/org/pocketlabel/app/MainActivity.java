package org.pocketlabel.app;

import androidx.activity.ComponentActivity;
import android.bluetooth.*;
import android.bluetooth.le.*;
import android.os.*;
import java.util.*;

@SuppressWarnings("deprecation")
public class MainActivity extends ComponentActivity {
    final Handler ui=new Handler(Looper.getMainLooper());

    BluetoothLeScanner scanner;
    ScanCallback scan;
    BluetoothGatt link;
    BluetoothGattCharacteristic tx;
    byte[] job;
    int pos;
    int chunkSize=20;
    static final int MAX_MTU=247, MIN_CHUNK=20, MAX_CHUNK=512;
    static final String DOCX_MIME="application/vnd.openxmlformats-officedocument.wordprocessingml.document";
    String peerName="蓝牙打印机";
    final String[] perms=Build.VERSION.SDK_INT>=31 ?
        new String[]{"android.permission.BLUETOOTH_SCAN","android.permission.BLUETOOTH_CONNECT"} :
        new String[]{"android.permission.ACCESS_FINE_LOCATION"};

    @Override public void onCreate(Bundle state){
        super.onCreate(state);
        NativeKt.install(this);
    }
    interface Listener { void receive(String[] values); }
    Listener listener;
    void send(byte[] data){
        if(job!=null)return;
        job=data;
        pos=0;
        for(String p:perms)if(checkSelfPermission(p)!=0){requestPermissions(perms,1);return;}
        start();
    }
    @Override public void onRequestPermissionsResult(int code,String[] p,int[] result){
        super.onRequestPermissionsResult(code,p,result);
        if(job==null)return;
        for(String permission:perms)if(checkSelfPermission(permission)!=0){finishJob("请允许蓝牙扫描与连接");return;}
        start();
    }
    private final Map<String,BluetoothDevice> found=new HashMap<>();
    private boolean quick, negotiating;
    private android.content.SharedPreferences prefs(){return getSharedPreferences("printer",MODE_PRIVATE);}
    private String saved(){return prefs().getString("id","");}
    private void event(String... parts){
        if(listener!=null)listener.receive(parts);
    }
    private void snapshot(){
        event("state",saved(),prefs().getString("model",""),prefs().getString("alias",""),
            prefs().getString("time",""),prefs().getString("idle","5"),link!=null&&tx!=null&&!negotiating?"1":"0");
    }
    private final Runnable idleClose=()->finishJob("空闲已断开");
    private void idle(){
        ui.removeCallbacks(idleClose);
        ui.postDelayed(idleClose,Integer.parseInt(prefs().getString("idle","5"))*60000L);
    }
    void command(String cmd){
        if(cmd.equals("state")){snapshot();return;}
        if(cmd.equals("cancel")&&job!=null&&job.length==0){finishJob("已取消");return;}
        if(cmd.startsWith("pick:")&&job!=null&&job.length==0&&link==null){
            BluetoothDevice d=found.get(cmd.substring(5));
            if(d!=null)connect(d,false);
            return;
        }
        if(job!=null)return;
        if(cmd.equals("forget")){
            prefs().edit().remove("id").remove("alias").remove("model").remove("time").apply();
            finishJob("已解除绑定");return;
        }
        if(cmd.equals("disconnect")){finishJob("已断开");return;}
        if(cmd.startsWith("alias:")&&cmd.length()<=70)prefs().edit().putString("alias",cmd.substring(6)).apply();
        if(cmd.matches("idle:(1|5|15|30)")){
            prefs().edit().putString("idle",cmd.substring(5)).apply();
            if(link!=null)idle();
        }
        snapshot();
    }
    void start(){
        ui.removeCallbacks(idleClose);
        BluetoothManager manager=getSystemService(BluetoothManager.class);
        BluetoothAdapter a=manager.getAdapter();
        if(a==null||(scanner=a.getBluetoothLeScanner())==null){finishJob("请打开蓝牙");return;}
        if(link!=null&&tx!=null){ready(link);return;}
        if(saved().isEmpty()&&job.length>0){finishJob("请先添加打印机");return;}
        if(BluetoothAdapter.checkBluetoothAddress(saved())){
            connect(a.getRemoteDevice(saved()),true);return;
        }
        for(BluetoothDevice d:manager.getConnectedDevices(BluetoothProfile.GATT)){
            String name=d.getName();
            if(name!=null&&name.toUpperCase(Locale.ROOT).contains("XFPT"))candidate(d,name);
        }
        scanDevices(false);
    }
    void connect(BluetoothDevice d,boolean direct){
        stopScan();
        quick=direct;
        String name=d.getName();
        peerName=name==null?"蓝牙打印机":name;
        chunkSize=MIN_CHUNK;
        event("stage",direct?"快速重连中":"正在连接打印机");
        link=d.connectGatt(this,false,callbacks,BluetoothDevice.TRANSPORT_LE);
        timeout(direct?5000:15000);
    }
    void candidate(BluetoothDevice d,String name){
        String address=d.getAddress();
        if(!saved().isEmpty()){
            if(address.equals(saved()))connect(d,false);
        }else if(found.put(address,d)==null)event("found",address,name==null?"蓝牙打印机":name);
    }
    private final Runnable wider=()->scanDevices(true);
    void scanDevices(boolean broad){
        stopScan();
        event("stage",saved().isEmpty()?"请选择附近的打印机":"正在查找已绑定的打印机");
        scan=new ScanCallback(){
            @Override public void onScanResult(int type,ScanResult r){
                if(scan!=this||r.getScanRecord()==null)return;
                BluetoothDevice d=r.getDevice();
                String name=r.getScanRecord().getDeviceName();
                if(name==null)name=d.getName();
                List<ParcelUuid> ids=r.getScanRecord().getServiceUuids();
                if(!broad||d.getAddress().equals(saved())||(name!=null&&name.toUpperCase(Locale.ROOT).contains("XFPT"))
                    ||(ids!=null&&(ids.contains(new ParcelUuid(id("af30")))||ids.contains(new ParcelUuid(id("ff00"))))))
                    candidate(d,name);
            }
            @Override public void onScanFailed(int code){if(scan==this)finishJob("扫描失败，请检查权限");}
        };
        List<ScanFilter> filters=new ArrayList<>();
        if(!broad)for(String uuid:new String[]{"af30","ff00"})
            filters.add(new ScanFilter.Builder().setServiceUuid(new ParcelUuid(id(uuid))).build());
        scanner.startScan(filters,new ScanSettings.Builder().setScanMode(ScanSettings.SCAN_MODE_LOW_LATENCY).build(),scan);
        if(!broad)ui.postDelayed(wider,3000);
        timeout(15000);
    }
    void fallback(){
        quick=false;
        if(link!=null){try{link.close();}catch(SecurityException ignored){}link=null;}
        scanDevices(false);
    }
    void stopScan(){
        ui.removeCallbacks(wider);
        if(scan!=null){
            try{scanner.stopScan(scan);}catch(IllegalStateException | SecurityException ignored){}
            scan=null;
        }
    }
    final Runnable expired=()->{if(quick)fallback();else finishJob(scan!=null?"未找到打印机，请检查电源或解除其他连接":"连接或写入超时，请检查出纸");};
    void timeout(int ms){ui.removeCallbacks(expired);ui.postDelayed(expired,ms);}
    UUID id(String s){return UUID.fromString("0000"+s+"-0000-1000-8000-00805f9b34fb");}
    final BluetoothGattCallback callbacks=new BluetoothGattCallback(){
        @Override public void onConnectionStateChange(BluetoothGatt g,int result,int state){
            ui.post(()->{
                if(g!=link)return;
                if(result!=0||state!=BluetoothProfile.STATE_CONNECTED){if(quick){fallback();return;}finishJob("连接中断，请检查出纸");return;}
                quick=false; timeout(15000);
                String n=g.getDevice().getName();
                if(n!=null&&!n.trim().isEmpty())peerName=n.trim();
                if(!g.discoverServices())finishJob("连接中断，请检查出纸");
            });
        }
        @Override public void onServicesDiscovered(BluetoothGatt g,int result){
            ui.post(()->{
                if(g!=link)return;
                BluetoothGattService service=g.getService(id("ff00"));
                if(result!=0||service==null){finishJob("未找到打印服务 FF00");return;}
                tx=service.getCharacteristic(id("ff02"));
                if(tx==null||(tx.getProperties()&BluetoothGattCharacteristic.PROPERTY_WRITE)==0){
                    finishJob("未发现可写 FF02 接口");return;
                }
                negotiating=true;
                timeout(15000);
                if(!g.requestMtu(MAX_MTU))completeConnection(g);
                else ui.postDelayed(()->{if(link==g&&negotiating)completeConnection(g);},1800);
            });
        }
        @Override public void onMtuChanged(BluetoothGatt g,int mtu,int status){
            ui.post(()->{
                if(g!=link||!negotiating)return;
                chunkSize=(status==0&&mtu>23)?Math.max(MIN_CHUNK,Math.min(mtu-3,MAX_CHUNK)):MIN_CHUNK;
                completeConnection(g);
            });
        }
        @Override public void onCharacteristicWrite(BluetoothGatt g,BluetoothGattCharacteristic ch,int result){
            ui.post(()->{
                if(g!=link||job==null)return;
                if(result!=0){finishJob("写入失败，请检查出纸");return;}
                ui.postDelayed(()->writeNext(g),20);
            });
        }
    };
    // Wait for the printer to rasterize the last block before releasing BLE.
    void completeConnection(BluetoothGatt g){
        negotiating=false;
        prefs().edit().putString("id",g.getDevice().getAddress()).putString("model",peerName)
            .putString("time",String.valueOf(System.currentTimeMillis()/1000)).apply();
        tx.setWriteType(BluetoothGattCharacteristic.WRITE_TYPE_DEFAULT);
        snapshot();
        ready(g);
    }
    void ready(BluetoothGatt g){
        if(job.length==0){complete("连接成功 · "+peerName);return;}
        event("stage","正在发送打印数据");
        writeNext(g);
    }
    void complete(String msg){
        ui.removeCallbacks(expired);
        job=null;
        found.clear();
        idle();
        snapshot();
        event("done",msg);
    }
    static int settleDelay(int bytes){
        int block=240*48;
        int blocks=Math.max(1,(bytes+block-1)/block);
        return Math.min(15000,Math.max(5000,blocks*3000));
    }
    void writeNext(BluetoothGatt g){
        if(link!=g||job==null)return;
        if(pos==job.length){
            int wait=settleDelay(job.length);
            ui.removeCallbacks(expired);
            ui.postDelayed(()->{if(link==g)complete("数据已发送，请检查出纸");},wait);
            return;
        }
        timeout(15000);
        int end=Math.min(pos+chunkSize,job.length);
        tx.setValue(Arrays.copyOfRange(job,pos,end));
        pos=end;
        if(!g.writeCharacteristic(tx))finishJob("无法写入，请检查出纸");
    }
    void finishJob(String message){
        ui.removeCallbacks(expired);
        stopScan();
        ui.removeCallbacks(idleClose);
        quick=negotiating=false;
        found.clear();
        tx=null;
        if(link!=null){try{link.close();}catch(SecurityException ignored){}link=null;}
        job=null;
        snapshot();
        event("done",message);
    }
    void confirmQuit(){
        if(isFinishing()||isDestroyed()||job!=null)return;
        new android.app.AlertDialog.Builder(this)
            .setTitle("退出口袋打印？")
            .setMessage("当前草稿不会保存。")
            .setNegativeButton("取消",null)
            .setPositiveButton("退出",(dialog,which)->{
                if(job==null)finishAndRemoveTask();
            }).show();
    }
    @Override protected void onDestroy(){
        listener=null;
        finishJob("已停止");
        super.onDestroy();
    }
}
