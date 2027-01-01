// Gleiche Aufbereitung wie update.js, nur für Windows ohne Zusatzprogramme (C# 5)
using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Net;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using System.Web.Script.Serialization;

namespace FlipFinder {
public static class Prices {
  const string Api = "https://umbralmarket.com/api/forever/v1";
  static readonly CultureInfo Inv = CultureInfo.InvariantCulture;

  public static Func<string, string> Fetch = Download; // im Test durch lokale Dateien ersetzt

  static Dictionary<string, object> Get(string path) {
    var js = new JavaScriptSerializer { MaxJsonLength = int.MaxValue };
    return (Dictionary<string, object>)js.DeserializeObject(Fetch(path));
  }
  static string Download(string path) {
    for (int attempt = 1; ; attempt++) {
      try {
        var q = (HttpWebRequest)WebRequest.Create(Api + path);
        q.UserAgent = "wow-flip-finder/1.0";
        q.AutomaticDecompression = DecompressionMethods.GZip;
        q.Timeout = q.ReadWriteTimeout = 60000;
        using (var r = q.GetResponse())
        using (var s = new StreamReader(r.GetResponseStream(), Encoding.UTF8)) return s.ReadToEnd();
      } catch (WebException) { if (attempt == 3) throw; Thread.Sleep(5000 * attempt); }
    }
  }
  internal static object[] Arr(object o) { return (object[])o; }
  internal static double Num(object o) { return o == null ? 0 : Convert.ToDouble(o, Inv); }
  static double Mid(IEnumerable<double> x) { var w = x.OrderBy(y => y).ToList(); return (w[(w.Count - 1) / 2] + w[w.Count / 2]) / 2; }
  static string S(double d) { return Math.Floor(d + 0.5).ToString("0", Inv); }

  // Texte aus news.txt als Lua-Zeichenkette; nichts daraus darf als Code gelten
  static string Lua(string s) { return "\"" + Regex.Replace(s, "[\\\\\"\\p{Cc}]", " ").Trim() + "\""; }
  static string Ids(string s) { return "{" + string.Join(",", s.Split(',').Select(x => x.Trim()).Where(x => Regex.IsMatch(x, "^[0-9]{1,7}$"))) + "}"; }
  // V-Zeilen: wann derselbe Feiertag zuletzt begann. Ergibt je Auktionshaus den Preis (mittlerer Marktwert von zwei Tagen
  // vorher bis einen Tag nachher), den die Ware dort beim letzten Mal zum Start hatte: ";Beginn:id:preis;..."
  static string LastStarts(string file, Dictionary<string, Dictionary<string, object>> hist, Dictionary<string, object[]> days) {
    var lines = (File.Exists(file) ? File.ReadAllLines(file, Encoding.UTF8) : new string[0]).Select(x => x.Split('|')).ToList();
    var epoch = new DateTime(1970, 1, 1); var res = new List<string>();
    foreach (var house in hist) {
      var list = new List<string>();
      foreach (var v in lines.Where(x => x[0] == "V" && x.Length == 3)) {
        DateTime start, last;
        if (!DateTime.TryParseExact(v[1].Trim(), "yyyy-MM-dd", Inv, DateTimeStyles.None, out start) || !DateTime.TryParseExact(v[2].Trim(), "yyyy-MM-dd", Inv, DateTimeStyles.None, out last)) continue;
        double from = (last.AddDays(-2) - epoch).TotalSeconds, to = (last.AddDays(2) - epoch).TotalSeconds;
        foreach (var k in lines.Where(x => x[0] == "K" && x.Length == 4 && x[1].Trim() == v[1].Trim()))
          foreach (Match m in Regex.Matches(k[3], @"(\d{1,7})=")) {
            object raw; if (!house.Value.TryGetValue(m.Groups[1].Value, out raw)) continue;
            var h = Arr(raw); var d = days[house.Key]; var p = new List<double>();
            for (int i = 0; i < h.Length && i < d.Length; i++) { double t = Num(d[i]); if (t >= from && t < to && h[i] != null) { var r = Arr(h[i]); if (Num(r[1]) > 0 && Num(r[3]) > 0) p.Add(Num(r[1])); } }
            p.Sort();
            if (p.Count >= 2) list.Add(S((start - epoch).TotalSeconds) + ":" + m.Groups[1].Value + ":" + S(Math.Round((p[(p.Count - 1) / 2] + p[p.Count / 2]) / 2)));
          }
      }
      res.Add("[\"" + house.Key + "\"]=\";" + string.Join(";", list) + ";\"");
    }
    return "laststart={" + string.Join(",", res) + "},\n";
  }
  static string News(string file) {
    var news = new List<string>(); var events = new List<string>(); var plans = new List<string>();
    foreach (var line in File.Exists(file) ? File.ReadAllLines(file, Encoding.UTF8) : new string[0]) {
      var p = line.Split('|'); DateTime a, b;
      if (p[0] == "N" && p.Length == 5 && DateTime.TryParseExact(p[1].Trim(), "yyyy-MM-dd", Inv, DateTimeStyles.None, out a) && DateTime.TryParseExact(p[2].Trim(), "yyyy-MM-dd", Inv, DateTimeStyles.None, out b))
        news.Add("{" + S((a - new DateTime(1970, 1, 1)).TotalSeconds) + "," + S((b - new DateTime(1970, 1, 1)).TotalSeconds + 86399) + "," + Lua(p[3]) + "," + Ids(p[4]) + "}");
      if (p[0] == "K" && p.Length == 4 && DateTime.TryParseExact(p[1].Trim(), "yyyy-MM-dd", Inv, DateTimeStyles.None, out a))
        plans.Add("{" + S((a - new DateTime(1970, 1, 1)).TotalSeconds) + "," + Lua(p[2]) + ",{" + string.Join(",", Regex.Matches(p[3], @"(\d{1,7})=(\d{1,2}(\.\d+)?)").Cast<Match>().Select(m => "{" + m.Groups[1].Value + "," + m.Groups[2].Value + "}")) + "}}");
      if (p[0] == "E" && p.Length == 4) events.Add("{{" + string.Join(",", p[1].Split(',').Where(x => x.Trim() != "").Select(Lua)) + "}," + Lua(p[2]) + "," + Ids(p[3]) + "}");
    }
    news.Reverse(); // neueste zuerst
    return "news={" + string.Join(",", news) + "},\nevents={" + string.Join(",", events) + "},\nplans={" + string.Join(",", plans) + "},\n";
  }

  public static string Update(string file, string modelFile, string newsFile) {
    ServicePointManager.SecurityProtocol |= (SecurityProtocolType)3072; // TLS 1.2
    var presets = Regex.Match(File.ReadAllText(file, Encoding.UTF8), @"presets=\{.*\}\}", RegexOptions.Singleline).Value;
    if (presets == "") throw new Exception("Data.lua ist beschädigt. Bitte neu installieren.");

    var keep = new HashSet<long>();
    var recipes = new List<string>();
    foreach (Dictionary<string, object> r in Arr(Get("/recipes?loc=de")["recipes"])) {
      long product = (long)Num(r["product"]);
      if (product > 0) keep.Add(product);
      var reag = new List<string>();
      foreach (var x in Arr(r["reagents"])) { var a = Arr(x); keep.Add((long)Num(a[0])); reag.Add(S(Num(a[0])) + "*" + S(Num(a[1]))); }
      recipes.Add(product + ":" + S(Num(r["spell"])) + ":" + S(Math.Max(1, Num(r["qty"]))) + ":" + r["profession"] + ":" + string.Join(",", reag));
    }

    var keys = new List<string>(); var rows = new Dictionary<string, Dictionary<long, Row>>(); var hist = new Dictionary<string, Dictionary<string, object>>();
    var other = new List<string>(); var names = new Dictionary<string, string>(); var sales = new SortedDictionary<long, string>(); // seltene Ware und Ausrüstung mit Namenszusatz, nur für die Item-Anzeige
    var info = new Dictionary<long, Row>(); object[] days = null; var allDays = new Dictionary<string, object[]>(); double ts = 0; int total = 0;
    foreach (Dictionary<string, object> set in Arr(Get("/houses?region=eu")["sets"])) {
      if ((bool)set["empty"]) continue;
      foreach (var fac in new[] { "alliance", "horde", "neutral" }) {
        var key = set["set"] + "-" + fac;
        var d = Get("/items?region=eu&set=" + set["set"] + "&faction=" + fac);
        ts = Math.Max(ts, Num(d["ts"]));
        var f = Arr(d["fields"]).Select(x => (string)x).ToList();
        int id = f.IndexOf("id"), bk = f.IndexOf("bkey"), sf = f.IndexOf("sfx"), mi = f.IndexOf("minp"), mk = f.IndexOf("mkt"), me = f.IndexOf("med"),
            so = f.IndexOf("sold_per_day"), av = f.IndexOf("avg_sale"), cl = f.IndexOf("cls"), qu = f.IndexOf("q"), qt = f.IndexOf("qty");
        var good = new Dictionary<long, Row>(); var thin = new SortedDictionary<long, List<string>>();
        foreach (var o in Arr(d["rows"])) {
          var r = Arr(o); long i = (long)Num(r[id]);
          double sold = Num(r[so]), avg = Num(r[av]), med = Num(r[me]);
          if (sold >= 5) info[i] = new Row { Sold = sold, Cls = Num(r[cl]), Quality = Num(r[qu]) };
          if (Num(r[mi]) <= 0) continue;
          bool variant = !string.IsNullOrEmpty(r[sf] as string) || !string.IsNullOrEmpty(r[bk] as string);
          if (variant || !(sold >= 1 && avg > 0) && !keep.Contains(i)) {
            var no = variant ? r[bk] as string : "0";
            if (fac == "neutral" || no == null || !Regex.IsMatch(no, "^[0-9]{1,7}$")) continue;
            if (!thin.ContainsKey(i)) thin[i] = new List<string>();
            if (variant && r[sf] is string) names[no] = (string)r[sf];
            thin[i].Add(no + ":" + S(Num(r[mi])) + ":" + S(Num(r[mk])) + ":" + S(med) + ":" + S(Num(r[qt])));
            if (avg > 0) sales[i] = i.ToString(Inv) + ":" + sold.ToString("0.#", Inv) + ":" + S(avg);
            continue;
          }
          good[i] = new Row { Min = Num(r[mi]), Mkt = Num(r[mk]), Target = avg > 0 ? Math.Min(med, avg) : med, Sold = sold, Qty = Num(r[qt]), Avg = avg };
        }
        total += good.Count; keys.Add(key); rows[key] = good;
        if (fac == "neutral") continue;
        other.Add("[\"" + key + "\"]=\";" + string.Join(";", thin.Select(p => p.Key.ToString(Inv) + "=" + string.Join(",", p.Value))) + ";\"");
        var h = Get("/history?region=eu&house=" + ((Dictionary<string, object>)set["houses"])[fac]);
        hist[key] = (Dictionary<string, object>)h["items"]; allDays[key] = Arr(h["days"]);
        if (days == null || Arr(h["days"]).Length < days.Length) days = Arr(h["days"]);
      }
    }
    // Ein kaputtes Modell darf die Preise nicht aufhalten
    int forecasts = 0; string trouble = "";
    try { forecasts = Forecast.Run(modelFile, rows, hist, info, days); } catch (Exception e) { trouble = " (Prognosen fehlen: " + e.Message + ")"; }
    // Mitte der Tagestiefs aus den letzten 7 Tagen; daraus schätzt das Addon, wofür man Ware wirklich los wird
    foreach (var p in hist) foreach (var x in p.Value) {
      Row r; if (!rows[p.Key].TryGetValue(long.Parse(x.Key, Inv), out r)) continue;
      var v = Arr(x.Value); var low = v.Skip(Math.Max(0, v.Length - 7)).Where(y => y != null && Num(Arr(y)[0]) > 0).Select(y => Num(Arr(y)[0])).OrderBy(y => y).ToList();
      // tiefster Preis der letzten 3 vollen Tage, ohne heute
      var last = v.Take(Math.Max(0, v.Length - 1)).Skip(Math.Max(0, v.Length - 4)).Where(y => y != null && Num(Arr(y)[0]) > 0).Select(y => Num(Arr(y)[0])).ToList();
      if (last.Count > 0) r.Low3 = last.Min();
      // üblicher Preis für Schnäppchen, nur solange der Markt ruhig ist: in den 10 Tagen davor nicht abgerutscht (gemessen, siehe Core.lua)
      var now = v.Length > 0 ? v[v.Length - 1] as object[] : null; var ten = v.Take(Math.Max(0, v.Length - 1)).Skip(Math.Max(0, v.Length - 11)).Where(y => y != null && Num(Arr(y)[0]) > 0 && Num(Arr(y)[1]) > 0).Select(y => Arr(y)).ToList();
      if (now != null && Num(now[1]) > 0 && ten.Count >= 8 && r.Sold >= 1) {
        double m = Mid(ten.Select(y => Num(y[1]))), three = Mid(ten.Skip(ten.Count - 3).Select(y => Num(y[1])));
        if (Num(now[1]) >= 0.85 * m && three >= 0.9 * m) { r.Bar = Math.Min(Mid(ten.Select(y => Num(y[0]))), Num(now[1])); if (r.Avg > 0) r.Bar = Math.Min(r.Bar, r.Avg); }
      }
      if (low.Count >= 4) r.Low = Math.Round((low[(low.Count - 1) / 2] + low[low.Count / 2]) / 2);
    }
    var houses = keys.Select(k => "[\"" + k + "\"]=\"" + string.Join(";", rows[k].Select(p => string.Join(":", p.Key.ToString(Inv), S(p.Value.Min), S(p.Value.Mkt), S(p.Value.Target), S(p.Value.Sold), p.Value.Dir.ToString(Inv), S(p.Value.Lo), S(p.Value.Hi), S(p.Value.Qty), S(p.Value.Low), S(p.Value.Low3), S(p.Value.Bar)))) + "\"").ToList();
    var history = hist.Select(p => "[\"" + p.Key + "\"]=\"" + string.Join(";", p.Value.Where(x => rows[p.Key].ContainsKey(long.Parse(x.Key, Inv))).Select(x => {
      var v = Arr(x.Value).Skip(Math.Max(0, Arr(x.Value).Length - 30)).ToArray(); return x.Key + ":" + string.Join(",", v.Select(y => y == null ? "0" : S(Num(Arr(y)[1])))) + "/" + string.Join(",", v.Select(y => y == null ? "0" : S(Num(Arr(y)[3])))); })) + "\"").ToList();
    // Lieber die alten Preise behalten als eine halbe Datei schreiben
    if (total < 5000 || recipes.Count < 1000 || ts <= 0) throw new Exception("Die Preisquelle lieferte zu wenige Daten. Die alten Preise bleiben erhalten.");
    var text = "-- Automatisch erzeugt. Data by Umbral Market: https://umbralmarket.com/forever\nFlipFinderData={ts=" + S(ts) + ",\nhouses={" + string.Join(",\n", houses)
      + "},\nhistory={" + string.Join(",\n", history) + "},\nvariants={" + string.Join(",\n", other) + "},\nsuffix={" + string.Join(",", names.Select(x => "[\"" + x.Key + "\"]=" + Lua(x.Value))) + "},\nsales=\";" + string.Join(";", sales.Values) + ";\",\nrecipes=\"" + string.Join(";", recipes) + "\",\n" + News(newsFile) + LastStarts(newsFile, hist, allDays) + presets + "\n";
    var tmp = file + ".neu";
    File.WriteAllText(tmp, text, new UTF8Encoding(false));
    File.Replace(tmp, file, null);
    return "Preise aktualisiert: " + total + " Einträge, " + forecasts + " Prognosen" + trouble + ", Stand " + new DateTime(1970, 1, 1, 0, 0, 0, DateTimeKind.Utc).AddSeconds(ts).ToLocalTime().ToString("dd.MM.yyyy HH:mm", Inv);
  }
}

public class Row { public double Avg, Bar, Low, Low3, Min, Mkt, Target, Sold, Qty, Cls, Quality, Lo, Hi; public int Dir; }

// Prognose: Merkmale aus dem Preisverlauf, dann Entscheidungsbäume aus model.txt (angelernt mit modell/train.py)
public static class Forecast {
  const double No = double.NaN;
  struct Node { public int F, L, R; public double V; public bool MissingLeft; }
  class Net { public double Base; public List<Node[]> Trees = new List<Node[]>(); }

  static Dictionary<string, Net> Load(string file, out string[] names) {
    var inv = CultureInfo.InvariantCulture; var res = new Dictionary<string, Net>(); Net cur = null; names = null;
    foreach (var line in File.ReadAllLines(file)) {
      if (line == "" || line[0] == '#') continue;
      var p = line.Split(' ');
      if (p[0] == "F") { names = p.Skip(1).ToArray(); continue; }
      if (p[0] == "M") { res[p[1]] = cur = new Net { Base = double.Parse(p[2], inv) }; continue; }
      cur.Trees.Add(p.Select(s => { var c = s.Split(',');
        return c.Length == 1 ? new Node { F = -1, V = double.Parse(c[0], inv) } : new Node { F = int.Parse(c[0], inv), V = double.Parse(c[1], inv), L = int.Parse(c[2], inv), R = int.Parse(c[3], inv), MissingLeft = c[4] == "1" }; }).ToArray());
    }
    return res;
  }
  static double Eval(Net n, double[] x) {
    double s = n.Base;
    foreach (var t in n.Trees) {
      int i = 0;
      while (t[i].F >= 0) { double v = x[t[i].F]; i = (double.IsNaN(v) ? t[i].MissingLeft : v <= t[i].V) ? t[i].L : t[i].R; }
      s += t[i].V;
    }
    return s;
  }
  static double At(double[] a, int t) { return t < 0 ? No : a[t]; }
  static List<double> Win(double[] a, int from, int to) { var r = new List<double>(); for (int i = Math.Max(0, from); i <= to; i++) if (!double.IsNaN(a[i])) r.Add(a[i]); return r; }
  static double Mean(double[] a, int from, int to, int min) { var w = Win(a, from, to); return w.Count < min ? No : w.Average(); }
  static double Median(List<double> w) { if (w.Count == 0) return No; w.Sort(); int n = w.Count; return n % 2 == 1 ? w[n / 2] : (w[n / 2 - 1] + w[n / 2]) / 2; }
  static double[] Sub(double[] a, double[] b) { var r = new double[a.Length]; for (int i = 0; i < r.Length; i++) r[i] = a[i] - b[i]; return r; }

  public static int Run(string file, Dictionary<string, Dictionary<long, Row>> rows, Dictionary<string, Dictionary<string, object>> hist, Dictionary<long, Row> info, object[] days) {
    if (!File.Exists(file)) return 0;
    string[] names; var nets = Load(file, out names);
    int n = days.Length, t = n - 1, count = 0;
    double wd = ((int)new DateTime(1970, 1, 1).AddSeconds(Prices.Num(days[t])).DayOfWeek + 6) % 7; // Montag = 0
    // Reihen je Haus: 0 Minimum, 1 Marktwert, 2 Median (Logarithmus), 3 log(1 + Menge)
    var S = new Dictionary<string, Dictionary<long, double[][]>>();
    foreach (var h in hist) {
      var m = S[h.Key] = new Dictionary<long, double[][]>();
      foreach (var p in h.Value) {
        long id = long.Parse(p.Key, CultureInfo.InvariantCulture); if (!info.ContainsKey(id)) continue;
        var v = Prices.Arr(p.Value); var a = new[] { new double[n], new double[n], new double[n], new double[n] };
        for (int i = 0; i < n; i++) {
          var x = v[v.Length - n + i] as object[]; bool ok = x != null && Prices.Num(x[0]) > 0 && Prices.Num(x[1]) > 0 && Prices.Num(x[2]) > 0;
          for (int k = 0; k < 4; k++) a[k][i] = !ok ? No : k == 3 ? Math.Log(1 + Prices.Num(x[3])) : Math.Log(Prices.Num(x[k]));
        }
        m[id] = a;
      }
    }
    foreach (var h in S) {
      // Bewegung des ganzen Marktes in diesem Haus
      var dm = new double[n]; for (int i = 0; i < n; i++) { int j = i; dm[i] = i == 0 ? No : Median(h.Value.Values.Select(a => a[1][j] - a[1][j - 1]).Where(x => !double.IsNaN(x)).ToList()); }
      double mk7 = t < 7 ? No : 0; for (int i = t - 6; i <= t && t >= 7; i++) mk7 += double.IsNaN(dm[i]) ? 0 : dm[i];
      foreach (var p in h.Value) {
        Row row; var a = p.Value; double[] mi = a[0], s = a[1], me = a[2], q = a[3];
        if (double.IsNaN(s[t]) || !rows[h.Key].TryGetValue(p.Key, out row)) continue;
        var others = S.Where(o => o.Key != h.Key && o.Value.ContainsKey(p.Key)).Select(o => o.Value[p.Key][1]).ToList();
        var ot = new double[n]; for (int i = Math.Max(0, t - 7); i < n; i++) { int j = i; ot[i] = Median(others.Select(o => o[j]).Where(x => !double.IsNaN(x)).ToList()); }
        var d = new double[n]; for (int i = 0; i < n; i++) d[i] = i == 0 ? No : s[i] - s[i - 1];
        double[] rel = Sub(s, ot), ms = Sub(mi, s); var w14 = Win(s, t - 13, t); var w10 = Win(d, t - 9, t); double av = w10.Count > 0 ? w10.Average() : 0, a7 = Mean(s, t - 6, t, 4);
        if (double.IsNaN(a7)) continue;
        var w7 = Win(s, t - 6, t); var nfo = info[p.Key];
        var f = new Dictionary<string, double> {
          { "d1", s[t] - At(s, t - 1) }, { "d2", s[t] - At(s, t - 2) }, { "d3", s[t] - At(s, t - 3) }, { "d7", s[t] - At(s, t - 7) },
          { "a3", s[t] - Mean(s, t - 2, t, 2) }, { "a7", s[t] - a7 }, { "a14", s[t] - Mean(s, t - 13, t, 8) }, { "m7", s[t] - Median(w7) },
          { "lo", w14.Count < 8 ? No : s[t] - w14.Min() }, { "hi", w14.Count < 8 ? No : s[t] - w14.Max() }, { "vol", w10.Count < 5 ? No : Math.Sqrt(w10.Sum(x => (x - av) * (x - av)) / (w10.Count - 1)) },
          { "q1", q[t] - At(q, t - 1) }, { "q7", q[t] - Mean(q, t - 6, t, 4) }, { "ql", q[t] - Math.Log(1 + nfo.Sold) },
          { "mim", ms[t] }, { "mem", me[t] - s[t] }, { "mim7", ms[t] - Mean(ms, t - 6, t, 4) }, { "rel", rel[t] }, { "rel7", rel[t] - Mean(rel, t - 6, t, 4) }, { "o1", ot[t] - At(ot, t - 1) },
          { "mk1", dm[t] }, { "mk7", mk7 }, { "cls", nfo.Cls }, { "ql2", nfo.Quality }, { "sold", Math.Log(1 + nfo.Sold) }, { "price", s[t] }, { "wd", wd },
          { "fall", Mean(s, t - 2, t, 2) - (t < 20 ? No : Mean(s, t - 29, t - 20, 5)) } };
        var v = names.Select(k => (double)(float)f[k]).ToArray();
        double p3 = Eval(nets["p3"], v), basis = Math.Exp(s[t]);
        row.Target = Math.Round(basis * Math.Exp(Eval(nets["p2"], v)));
        row.Lo = basis * Math.Exp(Math.Min(p3, Eval(nets["lo"], v))); row.Hi = basis * Math.Exp(Math.Max(p3, Eval(nets["hi"], v)));
        row.Dir = p3 < -.3 ? 1 : p3 < -.1 ? 2 : p3 < .05 ? 3 : p3 < .15 ? 4 : p3 < .3 ? 5 : 6;
        count++;
      }
    }
    return count;
  }
}
}
