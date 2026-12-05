//+------------------------------------------------------------------+
//|                                               Trend Detector.mq5 |
//|      Pendeteksi tren "sungguhan" (bukan kedipan) untuk kalibrasi |
//|      jendela entry pasca-tren EA Auto Martingale Grid BB.        |
//+------------------------------------------------------------------+
//| CARA KERJA (dinilai pada candle TERTUTUP, sama seperti EA):      |
//|                                                                  |
//| Tren dinyatakan MULAI jika salah satu terpenuhi (prioritas B>A>C)|
//|  A. TREN BERARAH (ketiganya):                                    |
//|     - ER(InpERPeriod) >= InpEREnter                              |
//|     - |+DI - -DI| >= InpDIEnter (arah = sisi DI yang dominan)    |
//|     - harga sudah bergerak >= InpMinMovePrice dari titik asal    |
//|       (low terendah / high tertinggi dalam InpERPeriod candle)   |
//|     Lebar BB sengaja TIDAK dipakai: volatil belum tentu berarah. |
//|  B. IMPULS (lonjakan): close sudah berjarak >= InpImpulseMove    |
//|     dari low terendah (naik) / high tertinggi (turun) dalam      |
//|     InpImpulseMinutes terakhir. Menangkap lonjakan berita yang   |
//|     terlalu cepat untuk ER/DI (keduanya rata-rata banyak candle).|
//|  C. TREN PELAN: perpindahan bersih close >= InpSlowMove dalam    |
//|     InpSlowMinutes terakhir, dihitung paling awal dari candle    |
//|     tren terakhir berhenti. Menangkap tren pelan yang bolak-balik|
//|     (ER rendah) tapi tetap memindahkan harga jauh -> berbahaya   |
//|     untuk grid walau lambat.                                     |
//|                                                                  |
//| Tren dinyatakan BERHENTI (struktur harga) jika:                  |
//|  - harga tidak membuat high baru (tren naik) / low baru (tren    |
//|    turun) selama InpExitNoNewMinutes, DAN range candle-candle    |
//|    dalam periode itu <= InpExitMaxRangePct % dari gerak tren     |
//|    (konsolidasi relatif terhadap besar tren), ATAU               |
//|  - tidak ada extreme baru selama 2 x InpExitNoNewMinutes         |
//|    (pengaman jika harga terus bolak-balik lebar).                |
//| Selama harga terus mencetak extreme baru, tren tetap menyala     |
//| walaupun ER rendah (naik/turun sambil bolak-balik).              |
//| Jika muncul tren sah (A atau B) ke arah sebaliknya DAN harga     |
//| sudah koreksi >= InpReversalPct % dari gerak tren (origin ->     |
//| extreme), tren lama ditutup dan tren baru dimulai (reversal).    |
//| Koreksi lebih kecil dianggap pullback: tren tetap berjalan.      |
//| Aturan yang sama berlaku selama InpReboundGuardMin setelah tren  |
//| berhenti: pantulan kecil ke arah berlawanan bukan tren baru.     |
//|                                                                  |
//| Ambang masuk (ketat) berbeda dengan aturan keluar (struktur)     |
//| -> status tidak berkedip saat nilai mondar-mandir di ambang.     |
//|                                                                  |
//| TAMPILAN:                                                        |
//|  - Candle biru = tren naik, oranye = tren turun, abu-abu =       |
//|    sideways (opsional). Warna bisa diubah lewat input.           |
//|  - Blok latar gelap = ZONA ENTRY: InpEntryWindowMin menit setelah|
//|    tren berhenti (jendela pasca-tren EA). Dipotong jika tren baru|
//|    muncul. Filter EA lain (zona BB, spread, news) tetap berlaku. |
//|  - Panah = tren terkonfirmasi mulai, tanda x = tren berhenti.    |
//|    Digambar di candle saat EA akan MENGETAHUINYA (tidak dilukis  |
//|    mundur), jadi jeda deteksi terlihat jujur.                    |
//|  - Panel kanan atas: status, pemicu (berarah/impuls), nilai      |
//|    filter, statistik tren di seluruh histori chart.              |
//|  - Data Window: ER, DI spread, gerak, impuls, status per candle. |
//|                                                                  |
//| DIPAKAI EA (iCustom, buffer):                                    |
//|  12 = status (1 naik, -1 turun, 0 sideways)                      |
//|  13 = akhir zona entry (waktu server); zona aktif jika status 0  |
//|       dan TimeCurrent() < nilai ini                              |
//|  14 = arah tren terakhir yang berhenti (1 naik, -1 turun)        |
//| Urutan input jangan diubah: EA mengirim parameter sesuai urutan. |
//| Baris "input group" IKUT dihitung sebagai parameter oleh iCustom |
//| (EA mengisinya dengan ""). Menambah/menghapus group atau input   |
//| = WAJIB menyesuaikan pemanggilan iCustom di EA.                  |
//|                                                                  |
//| Periode ER/DI dalam candle (sama dengan EA) -> pasang di chart   |
//| dengan timeframe filter EA (default M15) agar hasilnya sama.     |
//| Jendela impuls & aturan berhenti dalam menit (tidak tergantung   |
//| timeframe). Indikator ini hanya membaca, tidak trading.          |
//+------------------------------------------------------------------+
#property copyright "Strategi Trading"
#property version   "1.52"
#property indicator_chart_window
#property indicator_buffers 16
#property indicator_plots   11

#property indicator_label1  "Tren"
#property indicator_type1   DRAW_COLOR_CANDLES
#property indicator_color1  clrDodgerBlue,clrOrange,clrDimGray

#property indicator_label2  "Tren naik mulai"
#property indicator_type2   DRAW_ARROW
#property indicator_color2  clrDodgerBlue
#property indicator_width2  2

#property indicator_label3  "Tren turun mulai"
#property indicator_type3   DRAW_ARROW
#property indicator_color3  clrOrange
#property indicator_width3  2

#property indicator_label4  "Tren berhenti"
#property indicator_type4   DRAW_ARROW
#property indicator_color4  clrYellow
#property indicator_width4  2

#property indicator_label5  "ER"
#property indicator_type5   DRAW_NONE
#property indicator_label6  "DI spread"
#property indicator_type6   DRAW_NONE
#property indicator_label7  "Gerak dari titik asal"
#property indicator_type7   DRAW_NONE
#property indicator_label8  "Impuls"
#property indicator_type8   DRAW_NONE
#property indicator_label9  "Status (1 naik, -1 turun, 0 sideways)"
#property indicator_type9   DRAW_NONE
#property indicator_label10 "Zona entry s/d (waktu server, unix)"
#property indicator_type10  DRAW_NONE
#property indicator_label11 "Arah tren terakhir yang berhenti (1/-1)"
#property indicator_type11  DRAW_NONE

//--- Buffer untuk EA (iCustom): 12 = status, 13 = akhir zona entry, 14 = arah tren terakhir

//--- Input
input group "=== ARAH (sama dengan filter EA) ==="
input int    InpERPeriod         = 20;     // Periode Efficiency Ratio (candle)
input int    InpDIPeriod         = 20;     // Periode ADX/DI (candle)
input group "=== A. TREN BERARAH (ambang masuk) ==="
input double InpEREnter          = 0.50;   // ER minimal
input double InpDIEnter          = 20.0;   // |+DI - -DI| minimal
input double InpMinMovePrice     = 8.0;    // Gerak minimal dari titik asal (satuan harga)
input group "=== B. IMPULS / LONJAKAN ==="
input double InpImpulseMove      = 25.0;   // Gerak minimal dalam jendela impuls (satuan harga), 0 = nonaktif
input int    InpImpulseMinutes   = 15;     // Jendela impuls (menit)
input group "=== C. TREN PELAN (perpindahan jangka panjang) ==="
input double InpSlowMove         = 30.0;   // Perpindahan bersih close minimal (satuan harga), 0 = nonaktif
input int    InpSlowMinutes      = 240;    // Dalam X menit terakhir (dihitung paling awal dari tren terakhir berhenti)
input group "=== REVERSAL DI TENGAH TREN ==="
input double InpReversalPct      = 50.0;   // Sinyal arah berlawanan hanya membalik tren jika harga sudah retrace >= X% dari gerak tren (0 = selalu)
input int    InpReboundGuardMin  = 480;    // Selama X menit setelah tren berhenti, tren arah berlawanan juga butuh retrace >= X% di atas (pantulan bukan tren), 0 = nonaktif
input group "=== TREN BERHENTI (struktur harga) ==="
input int    InpExitNoNewMinutes = 120;    // Tanpa high/low baru selama X menit
input double InpExitMaxRangePct  = 40.0;   // DAN range periode itu <= X% dari gerak tren, 0 = tidak dicek
input group "=== ZONA ENTRY (jendela pasca-tren EA) ==="
input bool   InpShowEntryZone    = true;   // Gambar zona entry setelah tren berhenti
input int    InpEntryWindowMin   = 120;    // Lama zona (menit), samakan dengan InpPostTrendWindowMin di EA
input color  InpEntryZoneColor   = C'40,60,70'; // Warna latar zona entry
input group "=== TAMPILAN ==="
input color  InpColorUp          = clrDodgerBlue; // Warna tren naik (candle & panah)
input color  InpColorDown        = clrOrange;     // Warna tren turun (candle & panah)
input color  InpColorEnd         = clrYellow;     // Warna tanda tren berhenti
input bool   InpColorSideways    = false;  // Warnai candle sideways abu-abu
input bool   InpShowPanel        = true;   // Tampilkan panel info (kanan atas)
input color  InpPanelColor       = clrWhite;
input bool   InpAutoRefresh      = true;   // Hitung ulang otomatis saat market tutup (false jika dipanggil dari EA)

//--- Buffer
double BufO[], BufH[], BufL[], BufC[], BufClr[];
double BufUp[], BufDn[], BufEnd[];
double BufER[], BufDIs[], BufMove[], BufImp[], BufState[];
double BufZoneEnd[], BufLastDir[];
double BufSince[];

int adx_handle = INVALID_HANDLE;
const string PFX = "TrendDet_";

int imp_bars = 1, exit_bars = 1, slow_bars = 1;   // konversi menit -> candle
int last_end_idx = 0;                      // candle tempat tren terakhir berhenti (titik awal pemicu C)
int last_trend_dir = 0;                    // arah tren terakhir yang sudah berhenti
double last_trend_peak = 0.0;              // extreme tren terakhir (untuk mengukur pantulan)
int guard_bars = 0;                        // InpReboundGuardMin dalam candle
double slow_net_last = 0.0;                // perpindahan pemicu C pada candle tertutup terakhir (panel)
bool calc_done = false;                    // perhitungan penuh pertama sudah berhasil?

//--- Zona entry terakhir (objek rectangle)
string   zone_name = "";
datetime zone_end_t = 0;
const string VERSION = "1.52";

//--- Tren yang sedang berjalan
int      tr_dir = 0, tr_peak_idx = 0;
int      tr_kind = 0;                      // pemicu tren berjalan: 1 = A berarah, 2 = B impuls, 3 = C pelan
datetime tr_origin_time = 0;
double   tr_origin_price = 0.0, tr_peak_price = 0.0;

//--- Statistik histori
int      st_count = 0, st_kind[4] = {0, 0, 0, 0};
double   st_sum_dur = 0.0, st_sum_move = 0.0;
datetime last_end_time = 0;
int      last_dur = 0;
double   last_move = 0.0;

//+------------------------------------------------------------------+
int OnInit()
  {
   if(InpERPeriod < 2 || InpDIPeriod < 2 || InpImpulseMinutes <= 0 || InpSlowMinutes <= 0 || InpExitNoNewMinutes <= 0)
     {
      Print("Input tidak valid: periode >= 2, menit impuls / pelan / berhenti > 0");
      return(INIT_PARAMETERS_INCORRECT);
     }

   int ps    = PeriodSeconds();
   imp_bars  = MathMax(1, InpImpulseMinutes * 60 / ps);
   slow_bars = MathMax(1, InpSlowMinutes * 60 / ps);
   exit_bars = MathMax(1, InpExitNoNewMinutes * 60 / ps);
   guard_bars = MathMax(0, InpReboundGuardMin * 60 / ps);

   SetIndexBuffer(0, BufO, INDICATOR_DATA);
   SetIndexBuffer(1, BufH, INDICATOR_DATA);
   SetIndexBuffer(2, BufL, INDICATOR_DATA);
   SetIndexBuffer(3, BufC, INDICATOR_DATA);
   SetIndexBuffer(4, BufClr, INDICATOR_COLOR_INDEX);
   SetIndexBuffer(5, BufUp, INDICATOR_DATA);
   SetIndexBuffer(6, BufDn, INDICATOR_DATA);
   SetIndexBuffer(7, BufEnd, INDICATOR_DATA);
   SetIndexBuffer(8, BufER, INDICATOR_DATA);
   SetIndexBuffer(9, BufDIs, INDICATOR_DATA);
   SetIndexBuffer(10, BufMove, INDICATOR_DATA);
   SetIndexBuffer(11, BufImp, INDICATOR_DATA);
   SetIndexBuffer(12, BufState, INDICATOR_DATA);
   SetIndexBuffer(13, BufZoneEnd, INDICATOR_DATA);
   SetIndexBuffer(14, BufLastDir, INDICATOR_DATA);
   SetIndexBuffer(15, BufSince, INDICATOR_CALCULATIONS);

   for(int p = 0; p < 11; p++)
      PlotIndexSetDouble(p, PLOT_EMPTY_VALUE, EMPTY_VALUE);

   PlotIndexSetInteger(0, PLOT_LINE_COLOR, 0, InpColorUp);
   PlotIndexSetInteger(0, PLOT_LINE_COLOR, 1, InpColorDown);
   PlotIndexSetInteger(1, PLOT_LINE_COLOR, InpColorUp);
   PlotIndexSetInteger(2, PLOT_LINE_COLOR, InpColorDown);
   PlotIndexSetInteger(3, PLOT_LINE_COLOR, InpColorEnd);

   PlotIndexSetInteger(1, PLOT_ARROW, 233);
   PlotIndexSetInteger(1, PLOT_ARROW_SHIFT, 15);
   PlotIndexSetInteger(2, PLOT_ARROW, 234);
   PlotIndexSetInteger(2, PLOT_ARROW_SHIFT, -15);
   PlotIndexSetInteger(3, PLOT_ARROW, 251);

   IndicatorSetString(INDICATOR_SHORTNAME, "Trend Detector");
   IndicatorSetInteger(INDICATOR_DIGITS, _Digits);

   adx_handle = iADX(_Symbol, PERIOD_CURRENT, InpDIPeriod);
   if(adx_handle == INVALID_HANDLE) { Print("Gagal memuat ADX"); return(INIT_FAILED); }

   // Saat market tutup (akhir pekan) tidak ada tick: jika data ADX belum siap
   // pada pemanggilan pertama, timer ini memicu perhitungan ulang sendiri.
   if(InpAutoRefresh) EventSetTimer(1);
   Print("Trend Detector v", VERSION, " dimuat | ER ", InpERPeriod, " DI ", InpDIPeriod,
         " | A ", DoubleToString(InpEREnter, 2), "/", DoubleToString(InpDIEnter, 1), "/", DoubleToString(InpMinMovePrice, 1),
         " | B ", DoubleToString(InpImpulseMove, 1), "/", InpImpulseMinutes, "m",
         " | C ", DoubleToString(InpSlowMove, 1), "/", InpSlowMinutes, "m",
         " | stop ", InpExitNoNewMinutes, "m/", DoubleToString(InpExitMaxRangePct, 0), "%",
         " | zona ", InpEntryWindowMin, "m | panel ", InpShowPanel, " | refresh ", InpAutoRefresh);

   return(INIT_SUCCEEDED);
  }

//+------------------------------------------------------------------+
void OnTimer()
  {
   if(calc_done) { EventKillTimer(); return; }
   ChartSetSymbolPeriod(0, _Symbol, PERIOD_CURRENT);   // paksa chart & indikator dihitung ulang
  }

//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   EventKillTimer();
   // Hanya instance yang menggambar boleh menghapus objek: EA menjalankan instance
   // tersembunyi (tanpa gambar) di chart yang sama dengan instance tampilan.
   if(InpShowPanel)     ObjectsDeleteAll(0, PFX + "panel_");
   if(InpShowEntryZone) ObjectsDeleteAll(0, PFX + "zone_");
   if(adx_handle != INVALID_HANDLE) IndicatorRelease(adx_handle);
  }

//+------------------------------------------------------------------+
int OnCalculate(const int rates_total,
                const int prev_calculated,
                const datetime &time[],
                const double &open[],
                const double &high[],
                const double &low[],
                const double &close[],
                const long &tick_volume[],
                const long &volume[],
                const int &spread[])
  {
   int first = MathMax(MathMax(InpERPeriod, InpDIPeriod * 2), MathMax(MathMax(imp_bars, slow_bars), exit_bars)) + 1;
   if(rates_total <= first + 1) return(0);
   if(BarsCalculated(adx_handle) < rates_total) return(prev_calculated);

   int start;
   if(prev_calculated == 0)
     {
      ArrayInitialize(BufO, EMPTY_VALUE);  ArrayInitialize(BufH, EMPTY_VALUE);
      ArrayInitialize(BufL, EMPTY_VALUE);  ArrayInitialize(BufC, EMPTY_VALUE);
      ArrayInitialize(BufClr, 2);
      ArrayInitialize(BufUp, EMPTY_VALUE); ArrayInitialize(BufDn, EMPTY_VALUE);
      ArrayInitialize(BufEnd, EMPTY_VALUE);
      ArrayInitialize(BufER, EMPTY_VALUE); ArrayInitialize(BufDIs, EMPTY_VALUE);
      ArrayInitialize(BufMove, EMPTY_VALUE); ArrayInitialize(BufImp, EMPTY_VALUE);
      ArrayInitialize(BufState, 0);        ArrayInitialize(BufSince, 0);
      ArrayInitialize(BufZoneEnd, 0);      ArrayInitialize(BufLastDir, 0);

      tr_dir = 0; tr_peak_idx = 0; tr_kind = 0; tr_origin_time = 0;
      last_end_idx = 0; slow_net_last = 0.0;
      last_trend_dir = 0; last_trend_peak = 0.0;
      ArrayInitialize(st_kind, 0);
      tr_origin_price = 0.0; tr_peak_price = 0.0;
      st_count = 0; st_sum_dur = 0.0; st_sum_move = 0.0;
      last_end_time = 0; last_dur = 0; last_move = 0.0;
      if(InpShowEntryZone) ObjectsDeleteAll(0, PFX + "zone_");   // instance tanpa gambar tidak menyentuh objek
      zone_name = ""; zone_end_t = 0;
      start = first;
     }
   else
      start = prev_calculated - 1;

   // +DI / -DI untuk candle start .. rates_total-1 (array kronologis)
   int cnt = rates_total - start;
   double dip[], dim[];
   if(CopyBuffer(adx_handle, 1, 0, cnt, dip) != cnt ||
      CopyBuffer(adx_handle, 2, 0, cnt, dim) != cnt) return(prev_calculated);

   // Candle tertutup diproses berurutan (mesin status butuh urutan waktu)
   for(int i = start; i < rates_total - 1; i++)
      ProcessBar(i, start, time, open, high, low, close, dip, dim);

   // Candle berjalan: hanya diwarnai sesuai status candle tertutup terakhir
   int f = rates_total - 1;
   BufState[f] = BufState[f - 1];
   BufSince[f] = BufSince[f - 1];
   BufZoneEnd[f] = BufZoneEnd[f - 1];
   BufLastDir[f] = BufLastDir[f - 1];
   BufUp[f] = EMPTY_VALUE; BufDn[f] = EMPTY_VALUE; BufEnd[f] = EMPTY_VALUE;
   BufER[f] = EMPTY_VALUE; BufDIs[f] = EMPTY_VALUE; BufMove[f] = EMPTY_VALUE; BufImp[f] = EMPTY_VALUE;
   PaintCandle(f, (int)BufState[f], open, high, low, close);

   // Panel: cukup diperbarui saat ada candle tertutup baru, atau paling sering
   // sekali per detik (sisa menit zona). Menggambar tiap tick sangat memperlambat
   // Strategy Tester visual.
   if(InpShowPanel)
     {
      static ulong last_panel_ms = 0;
      ulong now_ms = GetTickCount64();
      if(start < rates_total - 1 || now_ms - last_panel_ms >= 1000)
        {
         DrawPanel(rates_total - 2, high, low);
         last_panel_ms = now_ms;
        }
     }

   calc_done = true;
   return(rates_total);
  }

//+------------------------------------------------------------------+
//| Mesin status untuk satu candle tertutup                           |
//+------------------------------------------------------------------+
void ProcessBar(int i, int start,
                const datetime &time[], const double &open[], const double &high[], const double &low[],
                const double &close[], const double &dip[], const double &dim[])
  {
   // --- A. Tren berarah: ER + DI + gerak dari titik asal ---
   double net = MathAbs(close[i] - close[i - InpERPeriod]);
   double tot = 0.0;
   for(int j = i - InpERPeriod + 1; j <= i; j++)
      tot += MathAbs(close[j] - close[j - 1]);
   double er = (tot > 0) ? net / tot : 0.0;

   double dp = dip[i - start], dm = dim[i - start];
   double di_spread = MathAbs(dp - dm);
   int    di_dir = (dp > dm) ? 1 : -1;

   int lo_idx = i, hi_idx = i;
   for(int j = i - InpERPeriod; j <= i; j++)
     {
      if(low[j]  < low[lo_idx])  lo_idx = j;
      if(high[j] > high[hi_idx]) hi_idx = j;
     }
   double move = (di_dir == 1) ? close[i] - low[lo_idx] : high[hi_idx] - close[i];
   bool directional = (er >= InpEREnter && di_spread >= InpDIEnter && move >= InpMinMovePrice);

   // --- B. Impuls: jarak close dari extreme dalam jendela impuls ---
   double ilo = low[i], ihi = high[i];
   for(int j = i - imp_bars + 1; j <= i; j++)
     {
      ilo = MathMin(ilo, low[j]);
      ihi = MathMax(ihi, high[j]);
     }
   double imp_up = close[i] - ilo, imp_dn = ihi - close[i];
   double imp    = MathMax(imp_up, imp_dn);
   int    imp_dir = 0;
   if(InpImpulseMove > 0 && imp >= InpImpulseMove)
      imp_dir = (imp_up >= imp_dn) ? 1 : -1;

   // --- C. Tren pelan: perpindahan bersih close dalam InpSlowMinutes, dihitung
   //     paling awal dari candle tren terakhir berhenti (agar tren yang baru
   //     selesai tidak langsung memicu dirinya lagi) ---
   int    slow_from = MathMax(i - slow_bars, last_end_idx);
   double slow_net  = close[i] - close[slow_from];
   int    slow_dir  = (InpSlowMove > 0 && MathAbs(slow_net) >= InpSlowMove) ? (slow_net > 0 ? 1 : -1) : 0;
   slow_net_last    = slow_net;

   // Sinyal tren baru: impuls (paling cepat), lalu berarah, lalu pelan
   int sig_dir = 0, sig_kind = 0, origin_from = i - MathMax(InpERPeriod, imp_bars);
   if(imp_dir != 0)      { sig_dir = imp_dir;  sig_kind = 2; }
   else if(directional)  { sig_dir = di_dir;   sig_kind = 1; }
   else if(slow_dir != 0){ sig_dir = slow_dir; sig_kind = 3; origin_from = slow_from; }

   int state = (int)BufState[i - 1];
   BufUp[i] = EMPTY_VALUE; BufDn[i] = EMPTY_VALUE; BufEnd[i] = EMPTY_VALUE;
   datetime bar_close = time[i] + PeriodSeconds();

   // Sinyal berlawanan di tengah tren baru dianggap reversal jika koreksinya
   // sudah dalam (>= InpReversalPct % dari gerak tren). Lebih kecil = pullback biasa.
   bool reverse = (state != 0 && sig_dir != 0 && sig_dir != state &&
                   RetracePct(state, close[i]) >= InpReversalPct);

   // Pantulan setelah tren: dalam InpReboundGuardMin setelah tren berhenti, sinyal
   // ke arah BERLAWANAN baru diakui jika harga sudah membalik >= InpReversalPct %
   // dari gerak tren tsb. Sinyal searah (tren lama berlanjut) tetap langsung diakui.
   if(state == 0 && sig_dir != 0 && sig_dir == -last_trend_dir &&
      guard_bars > 0 && i - last_end_idx <= guard_bars && last_move > 0)
     {
      double rebound = (last_trend_dir == -1) ? close[i] - last_trend_peak : last_trend_peak - close[i];
      if(rebound / last_move * 100.0 < InpReversalPct)
         sig_dir = 0;
     }

   if(state == 0)
     {
      if(sig_dir != 0)
        {
         StartTrend(i, sig_dir, sig_kind, origin_from, time, high, low);
         state = sig_dir;
        }
     }
   else if(reverse)
     {
      // Reversal: tren lama ditutup, tren baru ke arah sebaliknya dimulai
      EndTrend(i, bar_close);
      StartTrend(i, sig_dir, sig_kind, origin_from, time, high, low);
      state = sig_dir;
     }
   else
     {
      // Tren berlanjut: catat extreme baru
      if(state == 1 && high[i] > tr_peak_price) { tr_peak_price = high[i]; tr_peak_idx = i; }
      if(state == -1 && low[i] < tr_peak_price) { tr_peak_price = low[i];  tr_peak_idx = i; }

      // Berhenti: tanpa extreme baru selama exit_bars DAN range kecil,
      // atau tanpa extreme baru selama 2 x exit_bars (pengaman)
      int since = i - tr_peak_idx;
      bool ended = false;
      if(since >= exit_bars)
        {
         double rhi = high[i], rlo = low[i];
         for(int j = i - exit_bars + 1; j <= i; j++)
           {
            rhi = MathMax(rhi, high[j]);
            rlo = MathMin(rlo, low[j]);
           }
         double trend_move = MathAbs(tr_peak_price - tr_origin_price);
         ended = (InpExitMaxRangePct <= 0 || rhi - rlo <= trend_move * InpExitMaxRangePct / 100.0) ||
                 since >= 2 * exit_bars;
        }
      if(ended)
        {
         EndTrend(i, bar_close);
         BufEnd[i] = close[i];
         OpenZone(bar_close, close[i]);
         state = 0;
        }
     }

   BufER[i]    = er;
   BufDIs[i]   = di_spread;
   BufMove[i]  = move;
   BufImp[i]   = imp;
   BufState[i] = state;
   BufSince[i] = (state != 0) ? i - tr_peak_idx : 0;
   BufZoneEnd[i] = (double)zone_end_t;   // EA: zona aktif jika status 0 dan waktu < nilai ini
   BufLastDir[i] = last_trend_dir;

   PaintCandle(i, state, open, high, low, close);
  }

//+------------------------------------------------------------------+
void StartTrend(int i, int dir, int kind, int origin_from,
                const datetime &time[], const double &high[], const double &low[])
  {
   // Titik asal = extreme berlawanan dalam jendela pemicu (A/B: ER atau impuls,
   // C: jendela tren pelan)
   int origin_idx = i;
   for(int j = MathMax(0, origin_from); j <= i; j++)
     {
      if(dir == 1  && low[j]  < low[origin_idx])  origin_idx = j;
      if(dir == -1 && high[j] > high[origin_idx]) origin_idx = j;
     }

   tr_dir          = dir;
   tr_kind         = kind;
   tr_origin_time  = time[origin_idx];
   tr_origin_price = (dir == 1) ? low[origin_idx] : high[origin_idx];
   tr_peak_price   = tr_origin_price;
   tr_peak_idx     = origin_idx;
   for(int j = origin_idx; j <= i; j++)
     {
      if(dir == 1  && high[j] >= tr_peak_price) { tr_peak_price = high[j]; tr_peak_idx = j; }
      if(dir == -1 && low[j]  <= tr_peak_price) { tr_peak_price = low[j];  tr_peak_idx = j; }
     }

   if(dir == 1) BufUp[i] = low[i];
   else         BufDn[i] = high[i];

   CutZone(time[i] + PeriodSeconds());   // tren baru menutup zona entry yang masih berjalan
  }

//+------------------------------------------------------------------+
//| Zona entry: dibuka saat tren berhenti, ditutup oleh tren baru     |
//+------------------------------------------------------------------+
void OpenZone(datetime t0, double price)
  {
   zone_end_t = t0 + InpEntryWindowMin * 60;
   if(!InpShowEntryZone) return;
   zone_name = PFX + "zone_" + IntegerToString((long)t0);
   ObjectCreate(0, zone_name, OBJ_RECTANGLE, 0, t0, 0.0, zone_end_t, price * 3.0);
   ObjectSetInteger(0, zone_name, OBJPROP_COLOR, InpEntryZoneColor);
   ObjectSetInteger(0, zone_name, OBJPROP_FILL, true);
   ObjectSetInteger(0, zone_name, OBJPROP_BACK, true);
   ObjectSetInteger(0, zone_name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, zone_name, OBJPROP_HIDDEN, true);
   ObjectSetString(0, zone_name, OBJPROP_TOOLTIP, "Zona entry " + TimeToString(t0, TIME_MINUTES) +
                   " - " + TimeToString(zone_end_t, TIME_MINUTES));
  }

void CutZone(datetime t)
  {
   if(t < zone_end_t)
     {
      zone_end_t = t;
      if(zone_name != "") ObjectSetInteger(0, zone_name, OBJPROP_TIME, 1, t);
     }
   zone_name = "";
  }

//+------------------------------------------------------------------+
//| Koreksi harga dari extreme tren, dalam % dari gerak tren          |
//+------------------------------------------------------------------+
double RetracePct(int state, double price)
  {
   double trend_move = MathAbs(tr_peak_price - tr_origin_price);
   if(trend_move <= 0) return 100.0;
   double retrace = (state == 1) ? tr_peak_price - price : price - tr_peak_price;
   return MathMax(0.0, retrace) / trend_move * 100.0;
  }

//+------------------------------------------------------------------+
void EndTrend(int i, datetime end_time)
  {
   if(tr_dir == 0) return;
   last_dur      = (int)(end_time - tr_origin_time);
   last_move     = MathAbs(tr_peak_price - tr_origin_price);
   last_end_time = end_time;
   last_end_idx  = i;
   last_trend_dir  = tr_dir;
   last_trend_peak = tr_peak_price;
   st_count++;
   if(tr_kind >= 1 && tr_kind <= 3) st_kind[tr_kind]++;
   st_sum_dur  += last_dur;
   st_sum_move += last_move;
   tr_dir = 0;
  }

//+------------------------------------------------------------------+
//| Pewarnaan candle sesuai status                                    |
//+------------------------------------------------------------------+
void PaintCandle(int i, int state, const double &open[], const double &high[], const double &low[], const double &close[])
  {
   if(state == 0 && !InpColorSideways)
     {
      BufO[i] = EMPTY_VALUE; BufH[i] = EMPTY_VALUE; BufL[i] = EMPTY_VALUE; BufC[i] = EMPTY_VALUE;
      return;
     }
   BufO[i] = open[i]; BufH[i] = high[i]; BufL[i] = low[i]; BufC[i] = close[i];
   BufClr[i] = (state == 1) ? 0 : (state == -1 ? 1 : 2);
  }

//+------------------------------------------------------------------+
//| Panel info                                                       |
//+------------------------------------------------------------------+
string FmtDur(int sec)
  {
   if(sec < 0) sec = 0;
   int m = sec / 60;
   return IntegerToString(m / 60) + "j" + IntegerToString(m % 60) + "m";
  }

void PanelLine(int row, string text)
  {
   string name = PFX + "panel_" + IntegerToString(row);
   if(ObjectFind(0, name) < 0)
     {
      ObjectCreate(0, name, OBJ_LABEL, 0, 0, 0);
      ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_RIGHT_UPPER);
      ObjectSetInteger(0, name, OBJPROP_ANCHOR, ANCHOR_RIGHT_UPPER);
      ObjectSetInteger(0, name, OBJPROP_XDISTANCE, 10);
      ObjectSetInteger(0, name, OBJPROP_YDISTANCE, 20 + row * 15);
      ObjectSetString(0, name, OBJPROP_FONT, "Consolas");
      ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 9);
      ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
     }
   ObjectSetInteger(0, name, OBJPROP_COLOR, InpPanelColor);
   ObjectSetString(0, name, OBJPROP_TEXT, text);
  }

void DrawPanel(int k, const double &high[], const double &low[])
  {
   int state = (int)BufState[k];
   string tf = StringSubstr(EnumToString((ENUM_TIMEFRAMES)Period()), 7);

   PanelLine(0, "TREND DETECTOR v" + VERSION + " " + tf);

   if(state != 0)
     {
      datetime now_close = iTime(_Symbol, PERIOD_CURRENT, 1) + PeriodSeconds();
      string kind_txt = (tr_kind == 2) ? " (impuls)" : (tr_kind == 3 ? " (pelan)" : " (berarah)");
      PanelLine(1, (state == 1 ? "TREN NAIK" : "TREN TURUN") + kind_txt +
                " sejak " + TimeToString(tr_origin_time, TIME_MINUTES) +
                " (" + FmtDur((int)(now_close - tr_origin_time)) + ", " +
                DoubleToString(MathAbs(tr_peak_price - tr_origin_price), 1) + ")");
     }
   else if(last_end_time > 0)
      PanelLine(1, "SIDEWAYS | tren stop " + TimeToString(last_end_time, TIME_DATE | TIME_MINUTES));
   else
      PanelLine(1, "SIDEWAYS | belum ada tren di histori");

   PanelLine(2, "A: ER " + DoubleToString(BufER[k], 2) + "/" + DoubleToString(InpEREnter, 2) +
                " DI " + DoubleToString(BufDIs[k], 1) + "/" + DoubleToString(InpDIEnter, 1) +
                " gerak " + DoubleToString(BufMove[k], 1) + "/" + DoubleToString(InpMinMovePrice, 1));
   PanelLine(3, "B: impuls " + DoubleToString(BufImp[k], 1) + "/" + DoubleToString(InpImpulseMove, 1) +
                " dlm " + IntegerToString(InpImpulseMinutes) + "m | C: " +
                DoubleToString(MathAbs(slow_net_last), 1) + "/" + DoubleToString(InpSlowMove, 1) +
                " dlm " + IntegerToString(InpSlowMinutes) + "m");

   if(state != 0)
     {
      int since_min = (int)BufSince[k] * PeriodSeconds() / 60;
      double close_k = iClose(_Symbol, PERIOD_CURRENT, 1);
      PanelLine(4, "Stop: tanpa " + (state == 1 ? "high" : "low") + " baru " + IntegerToString(since_min) + "/" +
                   IntegerToString(InpExitNoNewMinutes) + "m | retrace " +
                   DoubleToString(RetracePct(state, close_k), 0) + "/" + DoubleToString(InpReversalPct, 0) + "%");
     }
   else if(zone_end_t > TimeCurrent())
      PanelLine(4, "ZONA ENTRY aktif, sisa " + IntegerToString((int)((zone_end_t - TimeCurrent() + 59) / 60)) + "m");
   else
      PanelLine(4, "Zona entry: tidak aktif (tunggu tren berhenti)");

   if(last_end_time > 0)
      PanelLine(5, "Tren terakhir: " + FmtDur(last_dur) + ", gerak " + DoubleToString(last_move, 1));
   else
      PanelLine(5, "Tren terakhir: -");

   if(st_count > 0)
      PanelLine(6, "Histori: " + IntegerToString(st_count) + " tren (A" + IntegerToString(st_kind[1]) +
                   " B" + IntegerToString(st_kind[2]) + " C" + IntegerToString(st_kind[3]) + "), rata2 " +
                   FmtDur((int)(st_sum_dur / st_count)) + ", " + DoubleToString(st_sum_move / st_count, 1));
   else
      PanelLine(6, "Histori: 0 tren");

   // Tidak memanggil ChartRedraw(): terminal menggambar ulang sendiri, memaksa
   // redraw di tiap pembaruan memperlambat chart & tester visual.
  }
//+------------------------------------------------------------------+
