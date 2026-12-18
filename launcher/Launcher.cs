using System;
using System.IO;
using System.Reflection;
using System.Diagnostics;
using System.Drawing;
using System.Net.NetworkInformation;
using System.Text.RegularExpressions;
using System.Threading;
using System.Threading.Tasks;
using System.Windows.Forms;
using Microsoft.Win32;

class Launcher : Form {
    internal static readonly string[] Files = {"volleyball.exe","volleyball.pck","steam_api64.dll"};
    static readonly string[] Mods = {"solo.gd","challenge.gd"};
    static readonly string Root = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),"JustVolleyballSoloPractice");
    const string Marker = "; Just Volleyball SoloPractice launcher";
    TextBox path = new TextBox {ReadOnly=true};
    Label status = new Label();
    Button play = new Button(), remove = new Button(), browse = new Button(), legacy = new Button();
    Process game;
    bool busy;
    System.Windows.Forms.Timer watch = new System.Windows.Forms.Timer {Interval=500};

    [STAThread] static void Main() {
        using (var mutex = new Mutex(false, @"Local\JustVolleyballSoloPractice")) {
            try { if (!mutex.WaitOne(0)) return; } catch (AbandonedMutexException) {}
            Application.EnableVisualStyles();
            Application.Run(new Launcher());
        }
    }
    internal static bool Valid(string dir) {
        return !String.IsNullOrEmpty(dir) && Array.TrueForAll(Files, f=>File.Exists(Path.Combine(dir,f)));
    }
    internal static string FindGame() {
        string steam = Registry.GetValue(@"HKEY_CURRENT_USER\Software\Valve\Steam","SteamPath",null) as string;
        if (String.IsNullOrEmpty(steam)) return "";
        string vdf = Path.Combine(steam,"steamapps","libraryfolders.vdf");
        if (File.Exists(vdf)) foreach (Match m in Regex.Matches(File.ReadAllText(vdf), "\"path\"\\s+\"([^\"]+)\"")) {
            string dir = Path.Combine(m.Groups[1].Value.Replace(@"\\",@"\"),"steamapps","common","just volleyball");
            if (Valid(dir)) return dir;
        }
        string local = Path.Combine(steam,"steamapps","common","just volleyball");
        return Valid(local) ? local : "";
    }
    static void CheckPath(string file) {
        if ((File.Exists(file) || Directory.Exists(file)) && (File.GetAttributes(file) & FileAttributes.ReparsePoint)!=0)
            throw new IOException("リンク先への書き込みはできません。");
    }
    internal static void Prepare(string source,string root) {
        if (!Valid(source) || String.Equals(Path.GetFullPath(source).TrimEnd('\\'),root,StringComparison.OrdinalIgnoreCase))
            throw new IOException("Steam の just volleyball フォルダーを選択してください。");
        CheckPath(root);
        string owner = Path.Combine(root,".owner");
        CheckPath(owner);
        if (Directory.Exists(root) && (!File.Exists(owner) || File.ReadAllText(owner)!=Marker))
            throw new IOException("専用フォルダーを確認できません。 " + root);
        Directory.CreateDirectory(root);
        File.WriteAllText(owner,Marker);
        foreach (string file in Files) {
            var src = new FileInfo(Path.Combine(source,file));
            var dest = new FileInfo(Path.Combine(root,file));
            CheckPath(dest.FullName);
            if (dest.Exists && src.Length==dest.Length && src.LastWriteTimeUtc==dest.LastWriteTimeUtc) continue;
            string temp = dest.FullName + ".tmp";
            CheckPath(temp);
            File.Copy(src.FullName,temp,true);
            File.Delete(dest.FullName);
            File.Move(temp,dest.FullName);
        }
        string folder = Path.Combine(root,"SoloPractice");
        CheckPath(folder);
        Directory.CreateDirectory(folder);
        foreach (string name in Mods) {
            string file = Path.Combine(folder,name);
            CheckPath(file);
            using (var input = typeof(Launcher).Assembly.GetManifestResourceStream(name))
            using (var output = File.Create(file)) input.CopyTo(output);
        }
        string cfg = Path.Combine(root,"override.cfg");
        CheckPath(cfg);
        File.WriteAllText(cfg,Marker+"\n[autoload]\nSoloPractice=\"*"+folder.Replace('\\','/')+"/solo.gd\"\n");
    }
    internal static void Remove(string root,bool old) {
        if (!Directory.Exists(root)) return;
        CheckPath(root);
        string owner = Path.Combine(root,".owner"), cfg = Path.Combine(root,"override.cfg");
        string folder = Path.Combine(root,"SoloPractice");
        CheckPath(folder);
        if (old) {
            string expected = "; Just Volleyball SoloPractice v1\n[autoload]\nSoloPractice=\"*"+folder.Replace('\\','/')+"/solo.gd\"\n";
            if (File.ReadAllText(cfg).Replace("\r\n","\n")!=expected) throw new IOException("旧版の設定と一致しないため削除を中止しました。");
        } else if (File.ReadAllText(owner)!=Marker) throw new IOException("専用フォルダーを確認できません。");
        foreach (string name in Mods) File.Delete(Path.Combine(folder,name));
        if (Directory.Exists(folder) && Directory.GetFileSystemEntries(folder).Length==0) Directory.Delete(folder);
        File.Delete(cfg);
        if (!old) {
            foreach (string name in Files) {
                File.Delete(Path.Combine(root,name));
                File.Delete(Path.Combine(root,name+".tmp"));
            }
            if (Directory.GetFileSystemEntries(root).Length==1) {
                File.Delete(owner);
                Directory.Delete(root);
            }
        }
    }
    Launcher() {
        Text="Just Volleyball | Solo Practice";
        Font=new Font("Yu Gothic UI",10);
        AutoScaleMode=AutoScaleMode.Dpi;
        ClientSize=new Size(520,300);
        FormBorderStyle=FormBorderStyle.FixedDialog;
        MaximizeBox=false;
        StartPosition=FormStartPosition.CenterScreen;
        Add(new Label(),"ソロ練習   /   Just Volleyball",20,14,470,32).Font=new Font(Font.FontFamily,15,FontStyle.Bold);
        Add(path,"",20,58,392,30);
        Add(browse,"参照…",420,55,80,32);
        Add(status,"",20,99,480,68);
        Add(play,"オフラインで起動",20,174,480,47);
        play.BackColor=Color.FromArgb(18,92,137);
        play.ForeColor=Color.White;
        Add(legacy,"Steam 側の旧版を削除",20,238,231,38);
        Add(remove,"専用環境をアンインストール",259,238,241,38);
        browse.Click+=delegate {
            using(var dialog=new OpenFileDialog {Filter="Just Volleyball|volleyball.exe"})
                if(dialog.ShowDialog()==DialogResult.OK) path.Text=Path.GetDirectoryName(dialog.FileName);
        };
        play.Click+=async delegate { await Launch(); };
        remove.Click+=delegate { Cleanup(false); };
        legacy.Click+=delegate { Cleanup(true); };
        FormClosing+=(s,e)=>{if(busy) {e.Cancel=true; WindowState=FormWindowState.Minimized;}};
        watch.Tick+=delegate { UpdateState(); };
        try {path.Text=FindGame();} catch(Exception ex) {MessageBox.Show(ex.Message);}
        UpdateState();
        watch.Start();
    }
    Control Add(Control c,string title,int x,int y,int w,int h) {
        c.Text=title; c.SetBounds(x,y,w,h); Controls.Add(c); return c;
    }
    static bool Online() {
        try {return NetworkInterface.GetIsNetworkAvailable();} catch {return true;}
    }
    void UpdateState() {
        if (busy) {
            if (game!=null && !game.HasExited && Online()) {
                status.Text="ネットワーク接続を検出したため、練習を終了します。";
                try {game.Kill();} catch(InvalidOperationException) {} catch(System.ComponentModel.Win32Exception) {status.Text="ゲームを手動で終了してください。";}
            }
            return;
        }
        bool valid=Valid(path.Text), online=Online();
        legacy.Enabled=valid && File.Exists(Path.Combine(path.Text,"override.cfg"));
        remove.Enabled=Directory.Exists(Root);
        browse.Enabled=true;
        play.Enabled=valid && !online;
        status.Text=!valid ? "参照から Steam 版の volleyball.exe を選択してください。" :
            (online ? "Steam をオフラインモードにして、Wi-Fi・有線 LAN 等を切断してください。" : "初回は専用環境にゲームをコピーします。")+
            "\n再接続すると練習を強制終了します。通信を遮断する機能はありません。"+
            (legacy.Enabled ? "\nSteam 側に override.cfg があります。旧版が残っていないか確認してください。" : "");
    }
    void Cleanup(bool old) {
        string dir=old ? path.Text : Root;
        if(MessageBox.Show("自己ベストを残し、次の場所から "+(old?"旧 SoloPractice":"専用環境")+" を削除しますか？\n"+dir,Text,MessageBoxButtons.YesNo)!=DialogResult.Yes) return;
        try {
            if(Process.GetProcessesByName("volleyball").Length>0) throw new IOException("ゲームを終了してください。");
            Remove(dir,old);
            UpdateState();
            MessageBox.Show("削除しました。");
        } catch(Exception ex) {MessageBox.Show(ex.Message);}
    }
    async Task Launch() {
        busy=true;
        browse.Enabled=play.Enabled=remove.Enabled=legacy.Enabled=false;
        try {
            if(Process.GetProcessesByName("volleyball").Length>0) throw new IOException("ゲームを終了してください。");
            status.Text="専用環境を準備しています…";
            string source=path.Text;
            await Task.Run(()=>Prepare(source,Root));
            if(Online()) throw new IOException("ネットワークを切断してください。");
            game=Process.Start(new ProcessStartInfo(Path.Combine(Root,"volleyball.exe")) {WorkingDirectory=Root,UseShellExecute=false});
            status.Text="練習中です。ネットワークに再接続すると強制終了します。";
            await Task.Run(()=>game.WaitForExit());
            if(game.ExitCode!=0) MessageBox.Show("ゲームが終了しました。終了コード "+game.ExitCode);
        } catch(Exception ex) {MessageBox.Show(ex.Message);}
        finally {
            if(game!=null) game.Dispose();
            game=null; busy=false; WindowState=FormWindowState.Normal; UpdateState();
        }
    }
}
