using System.Drawing;
using System.Drawing.Drawing2D;
using System.Windows.Forms;

// Design coordinates follow JustVolleyballInJapanese/tools/patch_ui.py.
static class InstallerArt {
    public static readonly Color Cream = Color.FromArgb(243,239,228);
    public static readonly Color Ink = Color.FromArgb(24,25,31);
    public static readonly Color Paper = Color.FromArgb(255,253,248);
    public static readonly Color Yellow = Color.FromArgb(255,214,62);
    public static readonly Color Blue = Color.FromArgb(48,103,255);
    static readonly Color Muted = Color.FromArgb(102,107,121);

    public static void Box(Graphics g, int x, int y, int w, int h, Color fill, int radius=9, Pen outline=null) {
        int d = radius*2;
        using (var shape = new GraphicsPath())
        using (var brush = new SolidBrush(fill)) {
            shape.AddArc(x,y,d,d,180,90);
            shape.AddArc(x+w-d,y,d,d,270,90);
            shape.AddArc(x+w-d,y+h-d,d,d,0,90);
            shape.AddArc(x,y+h-d,d,d,90,90);
            shape.CloseFigure();
            g.FillPath(brush,shape);
            if (outline!=null) g.DrawPath(outline,shape);
        }
    }

    static void Caption(Graphics g, string text, int x, int y, float size, Color color,
                        StringAlignment align=StringAlignment.Center, bool bold=true, string family="Yu Gothic UI") {
        using (var font = new Font(family,size,bold ? FontStyle.Bold : FontStyle.Regular,GraphicsUnit.Pixel))
        using (var brush = new SolidBrush(color))
        using (var format = new StringFormat {Alignment=align,LineAlignment=StringAlignment.Center})
            g.DrawString(text,font,brush,x,y,format);
    }

    static void Card(Graphics g, Pen edge, int x, int y, int angle, Color color, string title, string subtitle, bool ball=false) {
        var state = g.Save();
        g.TranslateTransform(x,y);
        g.RotateTransform(angle);
        Box(g,-78,-101,161,210,Ink);
        Box(g,-83,-106,161,210,color,9,edge);
        using (var line = new Pen(Paper,2)) {
            g.DrawLine(line,-80,38,76,38);
            g.DrawLine(line,-80,68,76,68);
            g.DrawLine(line,0,-103,0,68);
        }
        g.FillRectangle(Brushes.White,-78,69,152,28);
        Caption(g,title,-67,-78,35,Ink,StringAlignment.Near,true,"Segoe UI");
        Caption(g,subtitle,0,83,13,Ink,family:"Segoe UI");
        if (ball) {
            g.FillEllipse(Brushes.White,-47,-49,94,94);
            g.DrawEllipse(edge,-47,-49,94,94);
            using (var blue = new Pen(Blue,9))
            using (var yellow = new Pen(Yellow,9)) {
                g.DrawArc(blue,-47,-49,94,94,172,160);
                g.DrawArc(yellow,-47,-49,94,94,-8,160);
            }
            g.DrawLine(edge,-43,-16,17,41);
            g.DrawLine(edge,-18,-45,43,11);
        } else {
            Point[] shirt = {new Point(-33,-22),new Point(-15,-36),new Point(15,-36),new Point(33,-22),
                new Point(45,-2),new Point(28,9),new Point(21,0),new Point(21,49),new Point(-21,49),
                new Point(-21,0),new Point(-28,9),new Point(-45,-2)};
            g.FillPolygon(Brushes.White,shirt);
            g.DrawPolygon(edge,shirt);
            Caption(g,"01",0,16,27,Blue);
        }
        g.Restore(state);
    }

    public static void Draw(Graphics g) {
        g.SmoothingMode=SmoothingMode.AntiAlias;
        using (var ring = new Pen(Color.FromArgb(229,225,215),6))
        using (var rule = new Pen(Color.FromArgb(217,213,203)))
        using (var edge = new Pen(Ink,2)) {
            g.DrawEllipse(ring,775,-230,415,415);
            g.DrawEllipse(ring,-270,270,335,335);
            g.DrawLine(edge,0,76,1000,76);
            Box(g,42,21,37,37,Yellow,5,edge);
            Caption(g,"jv",61,38,27,Ink,family:"Segoe UI");
            Caption(g,"JUST VOLLEYBALL",88,38,19,Ink,StringAlignment.Near,true,"Segoe UI");
            Caption(g,"ソロ練習 MOD",290,40,13,Muted,StringAlignment.Near,false);
            Box(g,833,24,125,30,Paper,7,edge);
            Caption(g,"FAN MADE  /  MOD",895,39,12,Ink,family:"Segoe UI");
            Box(g,44,107,221,27,Paper,7,edge);
            Caption(g,"●  SOLO PRACTICE MOD",154,120,12,Blue,family:"Segoe UI");
            Caption(g,"Just Volleyball",33,182,57,Ink,StringAlignment.Near,true,"Segoe UI");
            Box(g,48,232,295,68,Ink);
            Box(g,44,227,295,68,Yellow,9,edge);
            Caption(g,"ソロ練習を",191,259,45,Ink);
            Caption(g,"Steam 版に追加",345,259,35,Blue,StringAlignment.Near);
            Caption(g,"ゲームを閉じてから操作してください。",44,327,16,Muted,StringAlignment.Near,false);
            Caption(g,"導入後は Steam から起動し、「練習」→「ソロ練習 / 無制限」を選んでください。",44,355,13,Muted,StringAlignment.Near,false);
            Card(g,edge,729,260,-12,Yellow,"01","YOUR COURT");
            Card(g,edge,858,259,12,Color.FromArgb(189,168,255),"02","YOUR PACE");
            Card(g,edge,794,227,3,Yellow,"PLAY","JUST VOLLEYBALL",true);
            Box(g,835,107,114,30,Ink);
            Box(g,832,103,114,30,Color.FromArgb(237,64,84),9,edge);
            Caption(g,"ソロ練習 / 無制限",889,118,13,Paper);

            g.DrawLine(rule,44,395,956,395);
            Caption(g,"01  ゲームフォルダーを選択",43,428,16,Ink,StringAlignment.Near);
            Caption(g,"volleyball.exe があるフォルダー",955,428,13,Muted,StringAlignment.Far,false);
            Box(g,44,452,768,49,Paper,6,edge);
            g.DrawLine(rule,44,658,956,658);
            Caption(g,"Windows / Steam 版",44,683,12,Muted,StringAlignment.Near,false);
            Caption(g,"非公式ファンメイド  ·  ソロ練習 MOD",955,683,12,Muted,StringAlignment.Far,false);
        }
    }
}

class ActionButton : Button {
    readonly Color fill;
    bool pressing;

    public ActionButton(bool primary=false) {
        fill=primary ? InstallerArt.Yellow : InstallerArt.Paper;
        Cursor=Cursors.Hand;
        FlatStyle=FlatStyle.Flat;
        DoubleBuffered=true;
    }

    protected override void OnMouseDown(MouseEventArgs e) {
        pressing=e.Button==MouseButtons.Left;
        base.OnMouseDown(e);
    }
    protected override void OnMouseCaptureChanged(System.EventArgs e) {
        pressing=false;
        base.OnMouseCaptureChanged(e);
        Invalidate();
    }

    protected override void OnPaint(PaintEventArgs e) {
        var g=e.Graphics;
        g.Clear(InstallerArt.Cream);
        g.SmoothingMode=SmoothingMode.AntiAlias;
        bool hover=ClientRectangle.Contains(PointToClient(MousePosition));
        int shift=pressing && hover ? 3 : 0;
        InstallerArt.Box(g,4,5,Width-5,Height-6,InstallerArt.Ink);
        using (var edge=new Pen(InstallerArt.Ink,2))
            InstallerArt.Box(g,1+shift,1+shift,Width-6,Height-6,hover ? InstallerArt.Yellow : fill,9,edge);
        TextRenderer.DrawText(g,Text,Font,new Rectangle(shift,shift,Width-4,Height-6),InstallerArt.Ink,
            TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter | TextFormatFlags.SingleLine);
        if (Focused) {
            using (var focus=new Pen(InstallerArt.Blue,2) {DashStyle=DashStyle.Dash})
                InstallerArt.Box(g,7,7,Width-18,Height-18,Color.Transparent,6,focus);
        }
    }
}
