package nl.rpg86x.astragetij.tests;
import android.app.*;
import android.content.*;
import android.os.*;
import android.view.*;
import android.webkit.*;
import java.util.concurrent.*;

public class WebTest extends Instrumentation {
    private WebView web;
    private WebView find(View v){if(v instanceof WebView)return (WebView)v;if(v instanceof ViewGroup)for(int i=0;i<((ViewGroup)v).getChildCount();i++){WebView found=find(((ViewGroup)v).getChildAt(i));if(found!=null)return found;}return null;}
    private String js(String script)throws Exception{CountDownLatch latch=new CountDownLatch(1);String[] result={null};runOnMainSync(()->web.evaluateJavascript(script,value->{result[0]=value;latch.countDown();}));if(!latch.await(5,TimeUnit.SECONDS))throw new AssertionError("JavaScript timed out");return result[0];}
    private void check(boolean value,String message){if(!value)throw new AssertionError(message);}
    @Override public void onCreate(Bundle b){super.onCreate(b);start();}
    @Override public void onStart(){Bundle result=new Bundle();try{
        Activity activity=startActivitySync(new Intent().setClassName(getTargetContext(),"nl.rpg86x.astragetij.MainActivity").addFlags(Intent.FLAG_ACTIVITY_NEW_TASK));waitForIdleSync();runOnMainSync(()->web=find(activity.getWindow().getDecorView()));
        long end=SystemClock.elapsedRealtime()+40000;
        while(SystemClock.elapsedRealtime()<end&&!"true".equals(js("Boolean(document.querySelector('#clock')?.textContent && document.querySelector('#tide')?.textContent !== 'Getij laden')")))SystemClock.sleep(1000);
        check("true".equals(js("Boolean(document.querySelector('#clock')?.textContent)")),"Live website/clock did not load");
        check("true".equals(js("typeof CoastData !== 'undefined' || Boolean(document.querySelector('#water'))")),"Coast canvas missing");
        js("document.querySelector('[data-lang=en]').click()");check("\"en\"".equals(js("document.documentElement.lang")),"English switch failed");
        js("document.querySelector('#about').click()");check("true".equals(js("document.querySelector('#panel').open")),"Information panel did not open");
        js("document.querySelector('#close').click();document.querySelector('[data-lang=nl]').click()");check("\"nl\"".equals(js("document.documentElement.lang")),"Dutch switch failed");
        result.putString("stream","PASS: Live Astra Getij page, clock, coast canvas, NL/EN and information panel\n");finish(Activity.RESULT_OK,result);
    }catch(Throwable e){result.putString("stream","FAIL: "+e+"\n");finish(Activity.RESULT_CANCELED,result);}}
}
