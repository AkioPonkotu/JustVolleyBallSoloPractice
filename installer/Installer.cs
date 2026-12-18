using System;
using System.IO;

using System.Diagnostics;
using System.Drawing;

using System.Text.RegularExpressions;
using System.Threading;

using System.Windows.Forms;
using Microsoft.Win32;

class Installer : Form {
    internal static readonly string[] Files = {"volleyball.exe","volleyball.pck","steam_api64.dll"};
    static readonly string[] Mods = {"solo.gd","challenge.gd"};
    [STAThread] static void Main() {
        using (var mutex = new Mutex(false, @"Local\JustVolleyballSoloPractice")) {
            try { if (!mutex.WaitOne(0)) return; } catch (AbandonedMutexException) {}
            Application.EnableVisualStyles();
            Application.Run(new Installer());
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
    const string Marker = "; Just Volleyball SoloPractice v1";
    internal static void Apply(string root,bool remove) {
        if (!Valid(root)) throw new IOException("Steam 版のゲームフォルダーを選択してください。");
        string folder = Path.Combine(root,"SoloPractice");
        string cfg = Path.Combine(root,"override.cfg");
        CheckPath(root);
        CheckPath(folder);
        CheckPath(cfg);
        string expected = Marker+"\n[autoload]\nSoloPractice=\"*"+folder.Replace('\\','/')+"/solo.gd\"\n";
        bool installed = File.Exists(cfg);
        if (installed && !String.Equals(File.ReadAllText(cfg).Replace("\r\n","\n"),expected,StringComparison.OrdinalIgnoreCase))
            throw new IOException("別の設定があるため override.cfg は変更できません。");
        if (!installed && (remove || Directory.Exists(folder)))
            throw new IOException("未導入または既存の SoloPractice フォルダーがあります。");
        foreach (string file in Mods) CheckPath(Path.Combine(folder,file));
        if (remove) {
            foreach (string file in Mods) File.Delete(Path.Combine(folder,file));
            if (Directory.Exists(folder) && Directory.GetFileSystemEntries(folder).Length==0) Directory.Delete(folder);
            File.Delete(cfg);
            return;
        }
        Directory.CreateDirectory(folder);
        try {
            foreach (string file in Mods) {
                string dest = Path.Combine(folder,file);
                string temp = Path.Combine(folder,Path.GetRandomFileName());
                using (var input = typeof(Installer).Assembly.GetManifestResourceStream(file))
                using (var output = new FileStream(temp,FileMode.CreateNew)) input.CopyTo(output);
                if (File.Exists(dest)) File.Replace(temp,dest,null);
                else File.Move(temp,dest);
            }
            if (!installed) {
                using (var output = new StreamWriter(new FileStream(cfg,FileMode.CreateNew))) output.Write(expected);
            }
        } catch {
            if (!installed && !File.Exists(cfg)) {
                foreach (string file in Mods) File.Delete(Path.Combine(folder,file));
                if (Directory.GetFileSystemEntries(folder).Length==0) Directory.Delete(folder);
            }
            throw;
        }
    }

    readonly TextBox path = new TextBox {
        ReadOnly=true, BorderStyle=BorderStyle.None, BackColor=InstallerArt.Paper,
        ForeColor=InstallerArt.Ink, AccessibleName="ゲームフォルダー"
    };
    readonly float scale;
    Installer() {
        Text="Just Volleyball | ソロ練習 MOD";
        AccessibleDescription="ゲームを閉じてから操作してください。導入後は Steam から起動し、「練習」→「ソロ練習 / 無制限」を選んでください。";
        DoubleBuffered=true;
        BackColor=InstallerArt.Cream;
        AutoScaleMode=AutoScaleMode.None;
        FormBorderStyle=FormBorderStyle.FixedDialog;
        MaximizeBox=false;
        StartPosition=FormStartPosition.CenterScreen;
        var area=Screen.FromPoint(Cursor.Position).WorkingArea;
        scale=Math.Min(1f,Math.Min((area.Width-24)/1000f,(area.Height-48)/710f));
        ClientSize=new Size(Px(1000),Px(710));
        Font=new Font("Yu Gothic UI",15*scale,FontStyle.Bold,GraphicsUnit.Pixel);
        path.Font=new Font("Yu Gothic UI",15*scale,GraphicsUnit.Pixel);
        Add(path,"",58,466,738,26);
        var browse=Add(new ActionButton(),"参照…",830,451,128,54);
        var install=Add(new ActionButton(true),"インストール / 更新  →",44,542,256,54);
        var remove=Add(new ActionButton(),"アンインストール",316,542,192,54);
        var hint=Add(new Label {ForeColor=Color.FromArgb(102,107,121),TextAlign=ContentAlignment.MiddleLeft},
            "",44,604,912,42);
        hint.Font=new Font("Yu Gothic UI",13*scale,GraphicsUnit.Pixel);
        hint.Text="ゲームフォルダーを検出できませんでした。「参照…」から選択してください。";
        path.TextChanged+=delegate {
            hint.Text="ゲームフォルダーの場所を確認してから、操作してください。";
        };
        browse.Click+=delegate {
            using(var dialog=new OpenFileDialog {Filter="Just Volleyball|volleyball.exe"})
                if(dialog.ShowDialog()==DialogResult.OK) path.Text=Path.GetDirectoryName(dialog.FileName);
        };
        install.Click+=delegate { Change(false); };
        remove.Click+=delegate { Change(true); };
        try {path.Text=FindGame();} catch(Exception ex) {MessageBox.Show(ex.Message);}
        Shown+=delegate { path.Select(0,0); };
    }
    protected override void OnPaint(PaintEventArgs e) {
        base.OnPaint(e);
        e.Graphics.ScaleTransform(scale,scale);
        InstallerArt.Draw(e.Graphics);
    }
    int Px(int value) { return (int)Math.Round(value*scale); }
    Control Add(Control c,string title,int x,int y,int w,int h) {
        c.Text=title; c.SetBounds(Px(x),Px(y),Px(w),Px(h)); Controls.Add(c); return c;
    }
    void Change(bool remove) {
        try {
            if(Process.GetProcessesByName("volleyball").Length>0) throw new IOException("ゲームを終了してください。");
            if(remove && MessageBox.Show("自己ベストを残して MOD を削除しますか？",Text,MessageBoxButtons.YesNo)!=DialogResult.Yes) return;
            Apply(path.Text,remove);
            MessageBox.Show(remove ? "削除しました。" : "導入しました。Steam からゲームを起動してください。");
        } catch(Exception ex) {MessageBox.Show(ex.Message);}
    }
}
