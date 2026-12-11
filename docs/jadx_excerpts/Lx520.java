package com.demo.sdk;

import android.os.AsyncTask;
import android.util.Log;
import com.google.android.exoplayer2.text.ttml.TtmlNode;
import java.io.UnsupportedEncodingException;
import java.net.URI;
import java.net.URLEncoder;
import org.apache.http.HttpResponse;
import org.apache.http.auth.UsernamePasswordCredentials;
import org.apache.http.client.methods.HttpGet;
import org.apache.http.impl.auth.BasicScheme;
import org.apache.http.impl.client.DefaultHttpClient;
import org.apache.http.params.BasicHttpParams;
import org.apache.http.params.HttpConnectionParams;
import org.apache.http.util.EntityUtils;

/* loaded from: classes.dex */
public class Lx520 {
    public static final int CHANGE_VIDEO_RESOLUTION = 4;
    public static final int CHECK_PASSWORD = 3;
    public static final int JOIN_WIFI = 2;
    public static final int START_SD_RECORD = 5;
    public static final int STOP_SD_RECORD = 6;
    public static final int UPDATE_PASSWORD = 1;
    private String a;
    private String b = "admin";
    private String c;
    private OnResultListener d;

    public interface OnResultListener {
        void onResult(Response response);
    }

    public class Response {
        public String body = "";
        public int statusCode = 0;
        public int type;

        public Response() {
        }
    }

    class a extends AsyncTask<String, Void, Response> {
        a() {
        }

        @Override // android.os.AsyncTask
        protected void onPreExecute() {
            super.onPreExecute();
        }

        /* JADX INFO: Access modifiers changed from: protected */
        @Override // android.os.AsyncTask
        /* renamed from: a, reason: merged with bridge method [inline-methods] */
        public Response doInBackground(String... strArr) {
            String str = strArr[0];
            int parseInt = Integer.parseInt(strArr[1]);
            Response response = Lx520.this.new Response();
            response.type = parseInt;
            try {
                BasicHttpParams basicHttpParams = new BasicHttpParams();
                HttpConnectionParams.setConnectionTimeout(basicHttpParams, 5000);
                HttpConnectionParams.setSoTimeout(basicHttpParams, 10000);
                DefaultHttpClient defaultHttpClient = new DefaultHttpClient(basicHttpParams);
                HttpGet httpGet = new HttpGet();
                httpGet.addHeader(BasicScheme.authenticate(new UsernamePasswordCredentials(Lx520.this.b, Lx520.this.c), "UTF-8", false));
                Log.d("url", str);
                httpGet.setURI(new URI(str));
                HttpResponse execute = defaultHttpClient.execute(httpGet);
                int statusCode = execute.getStatusLine().getStatusCode();
                response.statusCode = statusCode;
                Log.d("code", Integer.toString(statusCode));
                if (statusCode == 200) {
                    response.body = EntityUtils.toString(execute.getEntity());
                    Log.d(TtmlNode.TAG_BODY, response.body);
                }
            } catch (Exception unused) {
            }
            return response;
        }

        /* JADX INFO: Access modifiers changed from: protected */
        @Override // android.os.AsyncTask
        /* renamed from: a, reason: merged with bridge method [inline-methods] */
        public void onPostExecute(Response response) {
            Lx520.this.d.onResult(response);
        }
    }

    public Lx520(String str, String str2) {
        this.c = "admin";
        this.a = str;
        if (str2.matches("")) {
            return;
        }
        this.c = str2;
    }

    private String a(String str) {
        try {
            return URLEncoder.encode(str, "UTF-8");
        } catch (UnsupportedEncodingException unused) {
            return str;
        }
    }

    private void a(String str, int i) {
        new a().execute(str, Integer.toString(i));
    }

    public void updatePassword(String str) {
        a("http://" + this.a + "/param.cgi?action=update&group=login&username=" + this.b + "&password=" + a(str), 1);
    }

    public void joinWifi(String str, String str2) {
        a("http://" + this.a + "/param.cgi?action=update&group=wifi&sta_ssid=" + a(str) + "&sta_auth_key=" + a(str2), 2);
    }

    public void checkPassword() {
        a("http://" + this.a + "/param.cgi?action=remove&group=userlogin&username=abcde_adsfadf_user100", 3);
    }

    public void changeVideoResolution(int i, int i2) {
        a("http://" + this.a + "/server.command?command=set_resol&type=h264&pipe=" + Integer.toString(i) + "&value=" + Integer.toString(i2), 4);
    }

    public void startSdReaord(int i) {
        a("http://" + this.a + "/server.command?command=start_record_pipe&type=h264&pipe=" + Integer.toString(i), 5);
    }

    public void stopSdReaord(int i) {
        a("http://" + this.a + "/server.command?command=stop_record&type=h264&pipe=" + Integer.toString(i), 6);
    }

    public void isRecord(int i) {
        a("http://" + this.a + "/server.command?command=is_pipe_record&type=h264&pipe=" + Integer.toString(i), 7);
    }

    public void Get_Online() {
        a("http://" + this.a + "/server.command?command=get_online", 8);
    }

    public void is_Notification() {
        a("http://" + this.a + "/SkyEye/ctrlAlarmInConfig.ncgi?doAction=read&ActItem=SCHEDULE", 9);
    }

    public void Set_Notification(int i) {
        a("http://" + this.a + "/SkyEye/ctrlAlarmInConfig.ncgi?doAction=write&btnType=Apply&ActItem=SCHEDULE&SCH0_Enable=" + i, 10);
    }

    public void Reload() {
        a("http://" + this.a + "/server.command?command=reload_config", 11);
    }

    public void Notification_To(String str, String str2) {
        a("http://" + this.a + "/param.cgi?action=update&group=xgpush&xg_devname=" + str + "&xg_account=" + str2, 12);
    }

    public void Get_Password() {
        a("http://" + this.a + "/param.cgi?action=list&group=login", 13);
    }

    public void Set_Password(String str) {
        a("http://" + this.a + "/param.cgi?action=update&group=login&username=admin&password=" + str, 14);
    }

    public void Set_SDRecord_Time(String str, String str2, String str3, String str4, String str5) {
        a("http://" + this.a + "/SkyEye/ctrlServerConfig.ncgi?doAction=write&Date=" + str + "&Hour=" + str2 + "&Minute=" + str3 + "&Second=" + str4 + "&SetNow=0&TimeZone=GMT" + str5, 15);
    }

    public void Get_Ssid_List() {
        a("http://" + this.a + "/server.command?command=get_wifilist", 16);
    }

    public void setPassword(String str) {
        this.c = str;
    }

    public void setOnResultListener(OnResultListener onResultListener) {
        this.d = onResultListener;
    }
}
