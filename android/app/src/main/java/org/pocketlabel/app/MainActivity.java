package org.pocketlabel.app;

import android.app.Activity;
import android.bluetooth.*;
import android.bluetooth.le.*;
import android.os.*;
import android.util.Base64;
import android.webkit.*;
import android.view.*;
import java.util.*;
import org.json.JSONObject;

@SuppressWarnings("deprecation")
public class MainActivity extends Activity {
    final Handler ui=new Handler(Looper.getMainLooper());
    WebView web;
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

    private ValueCallback<android.net.Uri[]> fileCallback;
    private final java.util.concurrent.ExecutorService pdfQueue =
        java.util.concurrent.Executors.newSingleThreadExecutor();
    private android.graphics.pdf.PdfRenderer pdfDoc;
    private int pdfID;

    private void selectFiles(){
        web.setWebChromeClient(new WebChromeClient(){
            @Override public boolean onShowFileChooser(WebView view,ValueCallback<android.net.Uri[]> callback,
                                                       FileChooserParams params){
                if(fileCallback!=null)fileCallback.onReceiveValue(null);
                fileCallback=callback;
                android.content.Intent pick=new android.content.Intent(android.content.Intent.ACTION_OPEN_DOCUMENT);
                pick.addCategory(android.content.Intent.CATEGORY_OPENABLE);
                String mime=DOCX_MIME;
                String[] accepted=params.getAcceptTypes();
                if(accepted!=null){
                    for(String t:accepted){
                        if(t==null)continue;
                        String lower=t.toLowerCase(Locale.ROOT);
                        if(lower.startsWith("image/")){mime="image/*";break;}
                        if(lower.endsWith(".docx")){mime=DOCX_MIME;break;}
                    }
                }
                pick.setType(mime);
                try{startActivityForResult(pick,41);}
                catch(android.content.ActivityNotFoundException e){callback.onReceiveValue(null);fileCallback=null;}
                return true;
            }
        });
    }

    @Override protected void onActivityResult(int request,int result,android.content.Intent data){
        super.onActivityResult(request,result,data);
        android.net.Uri uri=result==RESULT_OK&&data!=null?data.getData():null;
        if(uri!=null&&!"content".equals(uri.getScheme()))uri=null;
        if(request==41&&fileCallback!=null){
            fileCallback.onReceiveValue(uri==null?null:new android.net.Uri[]{uri});
            fileCallback=null;
        }else if(request==42){
            if(uri==null){pdfReply(pdfID,null,"");return;}
            renderPDF(uri,1,pdfID);
        }
    }

    private void pdfRequest(int page,int id){
        if(isDestroyed()||job!=null)return;
        pdfID=id;
        if(page<=0){
            pdfQueue.execute(this::closePdf);
            if(page<0)return;
            android.content.Intent pick=new android.content.Intent(android.content.Intent.ACTION_OPEN_DOCUMENT);
            pick.addCategory(android.content.Intent.CATEGORY_OPENABLE);
            pick.setType("application/pdf");
            try{startActivityForResult(pick,42);}
            catch(android.content.ActivityNotFoundException e){pdfReply(id,0,"");}
        }else renderPDF(null,page,id);
    }
    private void closePdf(){
        if(pdfDoc!=null){pdfDoc.close();pdfDoc=null;}
    }
    private void pdfReply(int id,Integer count,String image){
        ui.post(()->{
            if(!isDestroyed()&&id==pdfID)
                web.evaluateJavascript("pdfResult("+id+","+count+",'"+image+"')",null);
        });
    }
    private void renderPDF(android.net.Uri uri,int index,int id){
        pdfQueue.execute(()->{
            try{
                if(uri!=null){
                    closePdf();
                    ParcelFileDescriptor fd=getContentResolver().openFileDescriptor(uri,"r");
                    if(fd==null)throw new java.io.IOException();
                    try{pdfDoc=new android.graphics.pdf.PdfRenderer(fd);}
                    catch(Exception ex){fd.close();throw ex;}
                }
                if(pdfDoc==null)throw new java.io.IOException();
                try(android.graphics.pdf.PdfRenderer.Page page=pdfDoc.openPage(index-1)){
                    float scale=Math.min(384f/page.getWidth(),3600f/page.getHeight());
                    int h=Math.max(1,Math.round(scale*page.getHeight()));
                    android.graphics.Bitmap bitmap=android.graphics.Bitmap.createBitmap(384,h,
                        android.graphics.Bitmap.Config.ARGB_8888);
                    bitmap.eraseColor(android.graphics.Color.WHITE);
                    android.graphics.Matrix transform=new android.graphics.Matrix();
                    transform.setScale(scale,scale);
                    transform.postTranslate((384-page.getWidth()*scale)/2,0);
                    page.render(bitmap,null,transform,android.graphics.pdf.PdfRenderer.Page.RENDER_MODE_FOR_PRINT);
                    java.io.ByteArrayOutputStream out=new java.io.ByteArrayOutputStream();
                    bitmap.compress(android.graphics.Bitmap.CompressFormat.PNG,100,out);
                    bitmap.recycle();
                    pdfReply(id,pdfDoc.getPageCount(),Base64.encodeToString(out.toByteArray(),Base64.NO_WRAP));
                }
            }catch(Exception e){pdfReply(id,0,"");}
        });
    }

    @Override public void onCreate(Bundle state){
        super.onCreate(state);
        web=new WebView(this);
        setContentView(web);
        if(Build.VERSION.SDK_INT>=35) web.setOnApplyWindowInsetsListener((v,insets)->{
            android.graphics.Insets i=insets.getInsets(WindowInsets.Type.systemBars()|WindowInsets.Type.ime());
            v.setPadding(i.left,i.top,i.right,i.bottom);
            return insets;
        });
        web.getSettings().setJavaScriptEnabled(true);
        web.getSettings().setAllowFileAccess(false);
        web.getSettings().setAllowContentAccess(false);
        web.setWebViewClient(new WebViewClient(){
            @Override public boolean shouldOverrideUrlLoading(WebView w,WebResourceRequest req){return true;}
        });
        selectFiles();
        web.addJavascriptInterface(new Object(){
            @JavascriptInterface public void quit(){
                ui.post(MainActivity.this::confirmQuit);
            }
            @JavascriptInterface public void pdf(int page,int id){
                ui.post(()->pdfRequest(page,id));
            }
            @JavascriptInterface public void send(String value){
                if(value.length()>270000)return;
                ui.post(()->{
                    if(job!=null||isDestroyed())return;
                    job="probe".equals(value)?new byte[0]:Base64.decode(value,Base64.DEFAULT);
                    pos=0;chunkSize=MIN_CHUNK;
                    for(String p:perms)if(checkSelfPermission(p)!=0){requestPermissions(perms,1);return;}
                    start();
                });
            }
        },"Android");
        web.loadUrl("file:///android_asset/index.html");
    }
    @Override public void onRequestPermissionsResult(int code,String[] p,int[] result){
        super.onRequestPermissionsResult(code,p,result);
        if(job==null)return;
        for(String permission:perms)if(checkSelfPermission(permission)!=0){finishJob("请允许蓝牙扫描与连接");return;}
        start();
    }
    void start(){
        BluetoothAdapter a=getSystemService(BluetoothManager.class).getAdapter();
        if(a==null||(scanner=a.getBluetoothLeScanner())==null){finishJob("请打开蓝牙");return;}
        scan=new ScanCallback(){
            @Override public void onScanResult(int type,ScanResult r){
                if(scan!=this||r.getScanRecord()==null)return;
                BluetoothDevice d=r.getDevice();
                String name=r.getScanRecord().getDeviceName();
                if(name==null||name.trim().isEmpty())name=d.getName();
                peerName=(name==null||name.trim().isEmpty())?"蓝牙打印机":name.trim();
                stopScan();
                link=d.connectGatt(MainActivity.this,false,callbacks,BluetoothDevice.TRANSPORT_LE);
                timeout(20000);
            }
            @Override public void onScanFailed(int code){if(scan==this)finishJob("扫描失败，请检查权限");}
        };
        List<ScanFilter> filters=Collections.singletonList(
            new ScanFilter.Builder().setServiceUuid(new ParcelUuid(id("ff00"))).build());
        scanner.startScan(filters,new ScanSettings.Builder()
            .setScanMode(ScanSettings.SCAN_MODE_LOW_LATENCY).build(),scan);
        timeout(12000);
    }
    void stopScan(){
        if(scan!=null){scanner.stopScan(scan);scan=null;}
    }
    final Runnable expired=()->finishJob("连接超时，请检查蓝牙、权限和出纸情况");
    void timeout(int ms){ui.removeCallbacks(expired);ui.postDelayed(expired,ms);}
    UUID id(String s){return UUID.fromString("0000"+s+"-0000-1000-8000-00805f9b34fb");}
    final BluetoothGattCallback callbacks=new BluetoothGattCallback(){
        @Override public void onConnectionStateChange(BluetoothGatt g,int result,int state){
            ui.post(()->{
                if(g!=link)return;
                if(result!=0||state!=BluetoothProfile.STATE_CONNECTED){finishJob("连接中断，请检查出纸");return;}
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
                    tx=null;
                    for(BluetoothGattCharacteristic c:service.getCharacteristics()){
                        if((c.getProperties()&BluetoothGattCharacteristic.PROPERTY_WRITE)!=0){tx=c;break;}
                    }
                }
                if(tx==null){finishJob("未发现可写打印接口");return;}
                if(job.length==0){
                    finishJob("测试通过 · "+peerName+" · 可写，已释放本次连接");return;
                }
                timeout(15000);
                if(!g.requestMtu(MAX_MTU)){
                    chunkSize=MIN_CHUNK;
                    tx.setWriteType(BluetoothGattCharacteristic.WRITE_TYPE_DEFAULT);
                    writeNext(g);
                }
            });
        }
        @Override public void onMtuChanged(BluetoothGatt g,int mtu,int status){
            ui.post(()->{
                if(g!=link||tx==null)return;
                chunkSize=(status==0&&mtu>23) ? Math.max(MIN_CHUNK,Math.min(mtu-3,MAX_CHUNK)) : MIN_CHUNK;
                tx.setWriteType(BluetoothGattCharacteristic.WRITE_TYPE_DEFAULT);
                writeNext(g);
            });
        }
        @Override public void onCharacteristicWrite(BluetoothGatt g,BluetoothGattCharacteristic ch,int result){
            ui.post(()->{
                if(g!=link)return;
                if(result!=0){finishJob("写入失败，请检查出纸");return;}
                ui.postDelayed(()->writeNext(g),20);
            });
        }
    };
    // Wait for the printer to rasterize the last block before releasing BLE.
    static int settleDelay(int bytes){
        int block=240*48;
        int blocks=Math.max(1,(bytes+block-1)/block);
        return Math.min(15000,Math.max(5000,blocks*3000));
    }
    void writeNext(BluetoothGatt g){
        if(link!=g)return;
        if(pos==job.length){
            int wait=settleDelay(job.length);
            timeout(wait);
            ui.postDelayed(()->{if(link==g)finishJob("数据已发送，请检查出纸");},wait);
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
        if(link!=null){link.close();link=null;}
        job=null;
        web.evaluateJavascript("report("+JSONObject.quote(message)+",true)",null);
    }
    private void confirmQuit(){
        if(isFinishing()||isDestroyed()||job!=null)return;
        new android.app.AlertDialog.Builder(this)
            .setTitle("退出口袋打印？")
            .setMessage("当前草稿不会保存。")
            .setNegativeButton("取消",null)
            .setPositiveButton("退出",(dialog,which)->{
                if(job==null)finishAndRemoveTask();
            }).show();
    }
    @Override public void onBackPressed(){
        web.evaluateJavascript("document.getElementById('home').hidden", result->{
            if("true".equals(result))web.evaluateJavascript("showCategory(null)",null);
            else if(job==null)super.onBackPressed();
        });
    }
    @Override protected void onDestroy(){
        finishJob("已停止");
        pdfQueue.execute(this::closePdf);
        pdfQueue.shutdown();
        web.destroy();
        super.onDestroy();
    }
}
