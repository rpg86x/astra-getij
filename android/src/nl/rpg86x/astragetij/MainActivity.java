package nl.rpg86x.astragetij;
import android.app.Activity;
import android.content.*;
import android.graphics.Color;
import android.net.Uri;
import android.os.Bundle;
import android.view.*;
import android.webkit.*;
import android.widget.*;

/** Android host for the existing bilingual HTTPS web app; no JavaScript/native bridge. */
public class MainActivity extends Activity {
    private static final String HOME="https://rpg86x.github.io/astra-getij/";
    private WebView web;
    private FrameLayout root;
    private LinearLayout error;
    private View fullscreen;
    private WebChromeClient.CustomViewCallback fullscreenCallback;
    private boolean internal(Uri uri){return "https".equals(uri.getScheme())&&"rpg86x.github.io".equals(uri.getHost())&&uri.getPath()!=null&&uri.getPath().startsWith("/astra-getij/");}
    @Override public void onCreate(Bundle state){
        super.onCreate(state);getWindow().setStatusBarColor(Color.rgb(6,23,34));getWindow().setNavigationBarColor(Color.rgb(6,23,34));
        root=new FrameLayout(this);root.setBackgroundColor(Color.rgb(6,23,34));setContentView(root);
        web=new WebView(this);web.setBackgroundColor(Color.rgb(6,23,34));root.addView(web,new FrameLayout.LayoutParams(-1,-1));
        WebSettings settings=web.getSettings();settings.setJavaScriptEnabled(true);settings.setDomStorageEnabled(true);settings.setAllowFileAccess(false);settings.setAllowContentAccess(false);settings.setMixedContentMode(WebSettings.MIXED_CONTENT_NEVER_ALLOW);
        CookieManager.getInstance().setAcceptThirdPartyCookies(web,false);
        error=new LinearLayout(this);error.setOrientation(1);error.setPadding(36,60,36,36);error.setBackgroundColor(Color.rgb(6,23,34));
        TextView message=new TextView(this);message.setText("Geen verbinding met Astra Getij. Controleer je internetverbinding.\n\nCannot connect to Astra Getij. Check your internet connection.");message.setTextColor(Color.WHITE);message.setTextSize(20);error.addView(message);
        Button retry=new Button(this);retry.setText("Opnieuw proberen / Retry");retry.setOnClickListener(v->{error.setVisibility(View.GONE);web.loadUrl(HOME);});error.addView(retry);root.addView(error,new FrameLayout.LayoutParams(-1,-1));error.setVisibility(View.GONE);
        web.setWebViewClient(new WebViewClient(){
            @Override public boolean shouldOverrideUrlLoading(WebView view,WebResourceRequest request){
                Uri uri=request.getUrl();if(internal(uri))return false;
                if("https".equals(uri.getScheme())||"http".equals(uri.getScheme()))try{startActivity(new Intent(Intent.ACTION_VIEW,uri));}catch(ActivityNotFoundException ignored){}
                return true;
            }
            @Override public void onReceivedError(WebView view,WebResourceRequest request,WebResourceError problem){if(request.isForMainFrame())error.setVisibility(View.VISIBLE);}
            @Override public void onReceivedHttpError(WebView view,WebResourceRequest request,WebResourceResponse response){if(request.isForMainFrame())error.setVisibility(View.VISIBLE);}
            @Override public void onPageFinished(WebView view,String url){
                if(internal(Uri.parse(url)))web.evaluateJavascript("document.querySelectorAll('a[download]').forEach(a=>a.hidden=true)",null);
            }
        });
        web.setWebChromeClient(new WebChromeClient(){
            @Override public void onShowCustomView(View view,CustomViewCallback callback){
                if(fullscreen!=null){callback.onCustomViewHidden();return;}
                fullscreen=view;fullscreenCallback=callback;root.addView(view,new FrameLayout.LayoutParams(-1,-1));web.setVisibility(View.GONE);
                root.setSystemUiVisibility(View.SYSTEM_UI_FLAG_FULLSCREEN|View.SYSTEM_UI_FLAG_HIDE_NAVIGATION|View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY);
            }
            @Override public void onHideCustomView(){leaveFullscreen();}
        });
        web.setDownloadListener((url,userAgent,disposition,mime,length)->Toast.makeText(this,"Deze download is voor macOS. / This download is for macOS.",Toast.LENGTH_LONG).show());
        if(state==null||web.restoreState(state)==null)web.loadUrl(HOME);
    }
    private void leaveFullscreen(){if(fullscreen==null)return;root.removeView(fullscreen);fullscreen=null;web.setVisibility(View.VISIBLE);root.setSystemUiVisibility(View.SYSTEM_UI_FLAG_VISIBLE);if(fullscreenCallback!=null){WebChromeClient.CustomViewCallback callback=fullscreenCallback;fullscreenCallback=null;callback.onCustomViewHidden();}}
    @Override public void onBackPressed(){if(fullscreen!=null)leaveFullscreen();else if(web.canGoBack())web.goBack();else super.onBackPressed();}
    @Override protected void onSaveInstanceState(Bundle state){web.saveState(state);super.onSaveInstanceState(state);}
    @Override protected void onPause(){web.onPause();super.onPause();}
    @Override protected void onResume(){super.onResume();web.onResume();}
    @Override protected void onDestroy(){leaveFullscreen();web.destroy();super.onDestroy();}
}
