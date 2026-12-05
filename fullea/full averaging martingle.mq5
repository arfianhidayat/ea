//+------------------------------------------------------------------+
//|                                  Auto_Martingale_Grid_BB_Mod.mq5 |
//|  Versi 4.5 (Sideways + BB Zone + News + Trend Detector + Weekend) |
//+------------------------------------------------------------------+
//| ALUR PROGRAM (dijalankan setiap tick):                           |
//|                                                                  |
//| 1. BACA POSISI TERBUKA                                           |
//|    Scan semua posisi di simbol ini (magic = InpMagicNumber atau  |
//|    magic = 0 / manual). Untuk Buy dan Sell dihitung terpisah:    |
//|    jumlah posisi, total lot, BEP (rata-rata harga tertimbang),   |
//|    harga open terakhir, lot posisi pertama, waktu posisi pertama.|
//|                                                                  |
//| 2. FILTER SIDEWAYS (3 syarat, SEMUA harus terpenuhi)             |
//|    Dihitung ulang hanya saat candle InpFilterTimeFrame baru,     |
//|    memakai candle yang sudah tertutup. HANYA untuk entry awal.   |
//|    a. BB Width %  = (upper - lower) / middle x 100               |
//|       di InpFilterTimeFrame, harus < InpMaxBBWidthPct            |
//|       -> menolak volatilitas tinggi                              |
//|    b. Efficiency Ratio = |close skrg - close N lalu| /           |
//|       jumlah |close[i] - close[i-1]| selama N candle             |
//|       di InpFilterTimeFrame, harus < InpMaxER                    |
//|       -> menolak harga yang bergerak lurus (tren pelan pun kena) |
//|    c. Arah tren di InpADXTimeFrame (default M15, periode 20      |
//|       -> cakupan ~5 jam, diperbarui tiap 15 menit):              |
//|       - |+DI - -DI| < InpMaxDISpread  (kondisi utama)            |
//|         DI hanya di-smoothing sekali -> jauh lebih responsif     |
//|         daripada ADX; spread kecil = tidak ada arah dominan      |
//|       - BUKAN (ADX naik 3 candle berturut DAN ADX >              |
//|         InpADXRiseFloor)  (rem: tren sedang membangun)           |
//|       Level ADX absolut TIDAK dipakai sebagai ambang karena      |
//|       lag-nya 2x periode: tinggi saat tren sudah usai, rendah    |
//|       saat tren baru mulai.                                      |
//|                                                                  |
//| 3. ENTRY AWAL (dua arah, Buy dan Sell diperiksa terpisah)        |
//|    Buka Sell dgn InpInitialLot jika SEMUA terpenuhi:             |
//|      - belum ada posisi Sell                                     |
//|      - dalam sesi trading (Asia/Eropa/US, jam WIB); jika         |
//|        InpUseSessionFilter = false, syarat ini selalu terpenuhi  |
//|        (EA entry 24 jam)                                         |
//|      - market sideways (3 filter di langkah 2 lolos semua),      |
//|        hanya jika InpUseSidewaysFilter = true (default false:    |
//|        digantikan zona Trend Detector, lihat JENDELA PASCA-TREN) |
//|      - spread (ask - bid) <= InpMaxSpread (0 = tidak dicek)      |
//|      - tidak dalam jendela berita (lihat FILTER NEWS di bawah)   |
//|      - bid di dalam zona entry BB (lihat di bawah)               |
//|      - guard intra-candle OK (lihat di bawah)                    |
//|      - dalam jendela pasca-tren (lihat di bawah)                 |
//|      - bukan Jumat malam / akhir pekan (lihat di bawah)          |
//|      - jika InpTrendFollowOnly: tren terakhir = TURUN            |
//|      - tidak sedang menutup basket Sell (lihat langkah 5)        |
//|    Buka Buy dgn InpInitialLot jika SEMUA terpenuhi:              |
//|      - belum ada posisi Buy                                      |
//|      - dalam sesi trading                                        |
//|      - market sideways (jika InpUseSidewaysFilter = true)        |
//|      - spread <= InpMaxSpread                                    |
//|      - tidak dalam jendela berita                                |
//|      - ask di dalam zona entry BB (lihat di bawah)               |
//|      - guard intra-candle OK (lihat di bawah)                    |
//|      - dalam jendela pasca-tren (lihat di bawah)                 |
//|      - bukan Jumat malam / akhir pekan (lihat di bawah)          |
//|      - jika InpTrendFollowOnly: tren terakhir = NAIK             |
//|      - tidak sedang menutup basket Buy (lihat langkah 5)         |
//|    Buy dan Sell BISA terbuka bersamaan (hedging dua arah).       |
//|                                                                  |
//|    FILTER NEWS (InpUseNewsFilter), dua lapis, cukup satu kena:   |
//|    a. Kalender ekonomi MT5: berita mata uang InpNewsCurrencies   |
//|       berdampak HIGH (atau HIGH+MODERATE jika InpNewsHighOnly =  |
//|       false). Entry ditahan dari InpNewsMinutesBefore sebelum    |
//|       sampai InpNewsMinutesAfter sesudah waktu berita. Dicek     |
//|       ulang tiap 60 detik. TIDAK tersedia di strategy tester.    |
//|    b. Blackout manual InpBlackout1..3 ("HH:MM-HH:MM", WIB):      |
//|       jendela tetap yang selalu berlaku, termasuk di tester.     |
//|       Default: 18:15-22:15 (data & sesi US) dan 03:00-09:00      |
//|       (rollover/swap & pasar tipis menjelang sesi Asia).         |
//|                                                                  |
//|    ZONA ENTRY BB: harga harus berjarak minimal InpBBZonePct      |
//|    (% dari lebar band) dari upper DAN lower band, yaitu:         |
//|      lower + zona  <=  harga  <=  upper - zona                   |
//|    Tujuannya mencegah Buy tepat di resistance / Sell tepat di    |
//|    support, dan mencegah re-entry langsung di titik TP grid      |
//|    sebelumnya (yang biasanya berada di tepi band).               |
//|    Band yang dipakai = cache filter (candle tertutup).           |
//|    InpBBZonePct = 0 menonaktifkan zona.                          |
//|    InpDirectionalZone = true (opsional, default false):          |
//|      Sell hanya jika bid >= middle, Buy hanya jika ask <= middle |
//|      -> menghilangkan hedging, entry searah mean-reversion.      |
//|                                                                  |
//|    GUARD INTRA-CANDLE (InpUseIntraGuard, dicek TIAP TICK):       |
//|    Filter sideways hanya menilai candle tertutup, jadi breakout  |
//|    di tengah candle berjalan tidak terlihat s.d. 15 menit.       |
//|    Guard ini menutup celah itu: jika range (high-low) candle     |
//|    filter yang sedang berjalan > InpMaxIntraRangePct % dari      |
//|    lebar BB cache, entry awal ditahan sampai candle selesai      |
//|    dan filter menilai ulang. Averaging tidak terpengaruh.        |
//|                                                                  |
//|    JENDELA PASCA-TREN (InpUsePostTrendWindow), via indikator     |
//|    "Trend Detector" (ditanam sebagai resource di .ex5 EA, dibaca |
//|    via iCustom di timeframe InpFilterTimeFrame):                 |
//|    Entry awal HANYA boleh selama InpPostTrendWindowMin menit     |
//|    sejak Trend Detector menyatakan tren berhenti (zona entry =   |
//|    blok gelap di chart indikator). Tren dideteksi 3 pemicu       |
//|    (berarah / impuls / pelan), berhenti berdasarkan struktur     |
//|    harga; pantulan & pullback < InpTD_ReversalPct bukan tren.    |
//|    Jika tren baru muncul, zona langsung ditutup. Sideways        |
//|    panjang tanpa tren = TIDAK ADA entry (disengaja).             |
//|    Parameter InpTD_* dikirim ke indikator: samakan dengan input  |
//|    indikator di chart agar yang terlihat = yang dipakai EA.      |
//|    Indikator tidak siap / tidak ditemukan -> entry ditahan.      |
//|    InpTrendFollowOnly (default false): di zona hanya buka posisi |
//|    SEARAH tren yang baru berhenti (setelah turun hanya Sell,     |
//|    setelah naik hanya Buy) -> tidak hedging dua arah.            |
//|    Averaging tidak terpengaruh.                                  |
//|                                                                  |
//|    FILTER AKHIR PEKAN (InpUseWeekendFilter):                     |
//|    Tidak ada entry awal dari Jumat InpFridayStopWIB s.d. market  |
//|    tutup (Sabtu pagi WIB), untuk menghindari gap pembukaan Senin.|
//|    Jam awal pembukaan Senin ditahan blackout harian 03:00-09:00. |
//|    Basket yang sudah terbuka TIDAK ditutup (averaging & TP tetap |
//|    jalan) -> basket tetap terpapar gap Senin.                    |
//|    Averaging tidak terpengaruh.                                  |
//|                                                                  |
//| 4. AVERAGING / MARTINGALE (per arah, tiap tick, tanpa filter     |
//|    sideways dan tanpa filter sesi)                               |
//|    Sell baru dibuka jika SEMUA terpenuhi:                        |
//|      - jumlah posisi Sell < InpMaxPositions                      |
//|      - bid >= harga Sell terakhir + InpGridDistance              |
//|    Buy baru dibuka jika SEMUA terpenuhi (kebalikan):             |
//|      - jumlah posisi Buy < InpMaxPositions                       |
//|      - ask <= harga Buy terakhir - InpGridDistance               |
//|    Lot averaging = lot posisi pertama x InpLotMultiplier^N       |
//|    (N = jumlah posisi saat ini), dibulatkan ke step broker.      |
//|                                                                  |
//| 5. TAKE PROFIT (per arah, tutup semua posisi arah tersebut)      |
//|    - 1 posisi   : TP = BEP +/- InpTakeProfitSingle               |
//|    - >= 2 posisi: TP = BEP +/- InpTakeProfitBEP                  |
//|    Sell ditutup saat ask <= TP, Buy ditutup saat bid >= TP.      |
//|    Penutupan bersifat PERSISTEN + ASYNC: begitu TP tersentuh,    |
//|    semua permintaan close dikirim sekaligus (SetAsyncMode) agar  |
//|    basket besar tertutup cepat dalam 1 tick. Posisi yang gagal   |
//|    tertutup di server terdeteksi dari scan posisi tick berikut   |
//|    dan dikirim ulang, sampai arah itu benar-benar kosong, walau  |
//|    harga sudah bergerak. Selama proses menutup, entry dan        |
//|    averaging arah tersebut ditahan.                              |
//|    Setelah tertutup, tick berikutnya kembali ke langkah 3.       |
//|                                                                  |
//| 6. DASHBOARD                                                     |
//|    Comment() di chart: status sesi, bid/ask/spread + status,     |
//|    status news (berita aktif / berikutnya / blackout), nilai &   |
//|    status 3 filter sideways, status guard intra-candle, status   |
//|    Trend Detector & zona entry (sisa menit, arah), akhir pekan,  |
//|    batas                                                         |
//|    zona entry BB & posisi harga di dalamnya, dan untuk tiap      |
//|    arah: jumlah posisi (+ tanda MENUTUP SEMUA saat penutupan     |
//|    basket berlangsung), total lot, floating, harga averaging     |
//|    berikutnya, BEP, dan target TP.                               |
//|                                                                  |
//| CATATAN:                                                         |
//| - Tidak ada Stop Loss. Risiko dibatasi hanya oleh InpMaxPositions|
//| - Semua satuan jarak (grid, TP, spread) dalam satuan HARGA       |
//|   mentah, bukan pips. Lebar BB dalam persen, ER tanpa satuan.    |
//| - Waktu berita dari kalender memakai waktu SERVER broker;        |
//|   sesi dan blackout manual memakai WIB (GMT+7).                  |
//| - EA tidak bergantung pada timeframe chart; semua indikator      |
//|   memakai timeframe eksplisit dari input.                        |
//| - Order entry & averaging dicek hasil eksekusinya. Order close   |
//|   dikirim ASYNC: yang dicek adalah keberhasilan kirim, eksekusi  |
//|   diverifikasi lewat scan posisi tick berikutnya (langkah 5).    |
//|   Semua kegagalan dicetak ke log Expert.                         |
//+------------------------------------------------------------------+
#property copyright "Strategi Trading"
#property link      "https://www.mql5.com"
#property version   "4.51"
// Indikator Trend Detector DITANAM ke dalam .ex5 EA ini saat compile (resource),
// jadi di VPS / Strategy Tester cukup file .ex5 EA saja.
// Syarat compile: MQL5\Indicators\Trend Detector.ex5 harus sudah ada (compile indikator dulu).
#resource "\\Indicators\\Trend Detector.ex5"
#define TD_RESOURCE "::Indicators\\Trend Detector.ex5"

#include <Trade\Trade.mqh>

//--- Input Parameters --- 
input group "=== SETTING LOT & GRID ==="
input double   InpInitialLot         = 0.01;
input double   InpGridDistance       = 2.0;     // Jarak Averaging
input int      InpMaxPositions       = 99;      // Maksimal Posisi Averaging
input double   InpTakeProfitSingle   = 1.0;
input double   InpTakeProfitBEP      = 1.0;     // TP BEP
input double   InpLotMultiplier      = 1.2;
input ulong    InpMagicNumber        = 88888;

input group "=== FILTER SIDEWAYS (dihitung per candle baru) ==="
input bool     InpUseSidewaysFilter  = false;      // Wajibkan 3 filter sideways untuk entry (false: diganti zona Trend Detector; BB tetap dipakai untuk zona harga & guard)
input ENUM_TIMEFRAMES InpFilterTimeFrame = PERIOD_M15; // Timeframe BB & Efficiency Ratio
input int      InpBBPeriod           = 10;         // Periode BB
input double   InpBBDeviation        = 2.0;        // Deviasi BB
input double   InpMaxBBWidthPct      = 1.0;        // Maks Lebar BB (% dari harga tengah)
input int      InpERPeriod           = 20;         // Periode Efficiency Ratio
input double   InpMaxER              = 0.4;        // Maks Efficiency Ratio (0=sideways, 1=trending)
input ENUM_TIMEFRAMES InpADXTimeFrame = PERIOD_M15; // Timeframe ADX/DI (konteks tren besar)
input int      InpADXPeriod          = 20;         // Periode ADX/DI (20 di M15 ~ cakupan 5 jam)
input double   InpMaxDISpread        = 14.0;       // Maks |+DI - -DI| (kecil = tidak ada arah dominan)
input double   InpADXRiseFloor       = 15.0;       // Rem: tolak jika ADX naik 3 candle berturut DAN ADX > nilai ini

input group "=== GUARD INTRA-CANDLE (dicek tiap tick) ==="
input bool     InpUseIntraGuard      = true;       // Tahan entry jika candle filter yang sedang berjalan bergerak besar
input double   InpMaxIntraRangePct   = 60.0;       // Maks range candle berjalan (% dari lebar BB cache)

input group "=== JENDELA ENTRY PASCA-TREN (indikator Trend Detector) ==="
input bool     InpUsePostTrendWindow = true;       // Entry awal hanya dalam zona entry Trend Detector
input int      InpPostTrendWindowMin = 120;        // Lama zona entry (menit) sejak tren berhenti
input bool     InpTrendFollowOnly    = false;      // Di zona hanya buka posisi searah tren yang baru berhenti
input bool     InpShowDetectorOnChart = true;      // Tampilkan Trend Detector (zona, warna tren, panel) di chart

input group "=== PARAMETER TREND DETECTOR (samakan dengan indikator di chart) ==="
input int      InpTD_ERPeriod        = 20;         // ER periode (candle)
input int      InpTD_DIPeriod        = 20;         // DI periode (candle)
input double   InpTD_EREnter         = 0.50;       // A: ER minimal
input double   InpTD_DIEnter         = 20.0;       // A: |+DI - -DI| minimal
input double   InpTD_MinMove         = 8.0;        // A: gerak minimal dari titik asal
input double   InpTD_ImpulseMove     = 25.0;       // B: impuls minimal (0 = nonaktif)
input int      InpTD_ImpulseMin      = 15;         // B: jendela impuls (menit)
input double   InpTD_SlowMove        = 30.0;       // C: perpindahan minimal (0 = nonaktif)
input int      InpTD_SlowMin         = 240;        // C: jendela perpindahan (menit)
input double   InpTD_ReversalPct     = 50.0;       // Pullback / pantulan < X% bukan tren baru
input int      InpTD_ReboundGuardMin = 480;        // Lama aturan pantulan setelah tren berhenti (menit)
input int      InpTD_ExitNoNewMin    = 120;        // Tren berhenti: tanpa high/low baru X menit
input double   InpTD_ExitRangePct    = 40.0;       // DAN range <= X% gerak tren

input group "=== FILTER AKHIR PEKAN ==="
input bool     InpUseWeekendFilter   = true;       // Tanpa entry awal Jumat malam s.d. market tutup
input string   InpFridayStopWIB      = "18:00";    // Mulai jam berapa (WIB) hari Jumat entry dihentikan

input group "=== ZONA ENTRY BOLLINGER BANDS ==="
input double   InpBBZonePct          = 10.0;       // Jarak minimal dari tepi BB (% lebar band), 0 = nonaktif
input bool     InpDirectionalZone    = false;      // true: Sell hanya di atas middle, Buy hanya di bawah middle

input group "=== AKTIVASI SESI TRADING ==="
input bool     InpUseSessionFilter   = false;     // true: entry hanya di sesi di bawah | false: entry 24 jam
input bool     InpUseAsia            = false;
input bool     InpUseEropa           = false;     
input bool     InpUseUS              = false;     
input string   InpAsiaStart          = "09:00";  
input string   InpAsiaEnd            = "14:00";  
input string   InpEropaStart         = "15:30";  
input string   InpEropaEnd           = "17:30";  
input string   InpUSStart            = "23:30";
input string   InpUSEnd              = "01:00";

input group "=== FILTER SPREAD ==="
input double   InpMaxSpread          = 0.4;      // Maks spread (satuan harga) untuk entry awal, 0 = nonaktif

input group "=== FILTER NEWS (Kalender Ekonomi MT5) ==="
input bool     InpUseNewsFilter      = true;     // Aktifkan filter berita
input string   InpNewsCurrencies     = "USD";    // Mata uang yang dipantau, pisahkan koma (mis. "USD,EUR")
input bool     InpNewsHighOnly       = true;     // true: hanya dampak tinggi | false: tinggi + sedang
input int      InpNewsMinutesBefore  = 180;      // Tahan entry X menit sebelum berita
input int      InpNewsMinutesAfter   = 60;       // Tahan entry X menit sesudah berita
input string   InpBlackout1          = "18:15-22:15"; // Jendela larangan manual WIB (cadangan, aktif juga di tester)
input string   InpBlackout2          = "03:00-09:00"; // Jendela larangan manual WIB
input string   InpBlackout3          = "";       // Jendela larangan manual WIB (kosong = tidak dipakai)

CTrade trade;

int AsiaStartMin, AsiaEndMin, EropaStartMin, EropaEndMin, USStartMin, USEndMin;
int bb_handle, adx_handle;

// Jendela blackout manual (menit WIB), -1 = tidak dipakai
int blackout_start[3] = {-1, -1, -1}, blackout_end[3] = {-1, -1, -1};

// Cache filter news, diperbarui tiap 60 detik
datetime news_last_check = 0;
bool     news_active = false;          // sedang dalam jendela before/after sebuah berita
bool     news_calendar_ok = false;     // kalender berhasil diakses (false di tester / offline)
string   news_active_name = "", news_next_name = "";
datetime news_active_time = 0, news_next_time = 0;

// Cache hasil filter sideways, diperbarui hanya saat candle InpFilterTimeFrame baru
datetime filter_last_bar = 0;
double   filter_bb_width_pct = 0.0, filter_er = 0.0, filter_adx = 0.0;
double   filter_bb_upper = 0.0, filter_bb_middle = 0.0, filter_bb_lower = 0.0;
double   filter_er_net = 0.0, filter_er_total = 0.0;
double   filter_di_plus = 0.0, filter_di_minus = 0.0, filter_di_spread = 0.0;
bool     filter_adx_rising = false, filter_adx_falling = false;
bool     filter_bb_ok = false, filter_er_ok = false, filter_adx_ok = false;

// Snapshot hasil filter sideways untuk satu titik waktu evaluasi
struct FilterSnap
  {
   double bb_upper, bb_middle, bb_lower, bb_width_pct;
   double er_net, er_total, er;
   double adx, di_plus, di_minus, di_spread;
   bool   adx_rising, adx_falling;
   bool   bb_ok, er_ok, adx_ok, sideways;
  };

// Trend Detector (iCustom). Buffer: 12 = status, 13 = akhir zona entry, 14 = arah tren terakhir
int td_handle = INVALID_HANDLE;
int td_vis_handle = INVALID_HANDLE;    // instance tampilan di chart
bool td_vis_added = false;
int friday_stop_min = 0;               // InpFridayStopWIB dalam menit

// Status penutupan basket: TP sudah tersentuh tapi belum semua posisi tertutup.
// Selama flag aktif, EA terus mencoba menutup tiap tick (apa pun harganya)
// sampai arah tersebut kosong, dan entry/averaging arah itu ditahan.
bool closing_buy = false, closing_sell = false;

// --- FUNGSI INISIALISASI UTAMA ---
int OnInit()
  {
   trade.SetExpertMagicNumber(InpMagicNumber);
   trade.SetDeviationInPoints(50);
   
   AsiaStartMin = TimeToMinutes(InpAsiaStart); AsiaEndMin = TimeToMinutes(InpAsiaEnd);
   EropaStartMin = TimeToMinutes(InpEropaStart); EropaEndMin = TimeToMinutes(InpEropaEnd);
   USStartMin = TimeToMinutes(InpUSStart); USEndMin = TimeToMinutes(InpUSEnd);

   if(InpUsePostTrendWindow && InpPostTrendWindowMin <= 0)
     { Print("InpPostTrendWindowMin harus > 0"); return(INIT_PARAMETERS_INCORRECT); }
   if(!InpUseSidewaysFilter && !InpUsePostTrendWindow)
      Print("PERINGATAN: filter sideways DAN zona Trend Detector sama-sama nonaktif -> entry awal tanpa filter kondisi market");

   friday_stop_min = TimeToMinutes(InpFridayStopWIB);

   ParseBlackout(InpBlackout1, 0);
   ParseBlackout(InpBlackout2, 1);
   ParseBlackout(InpBlackout3, 2);

   // Inisialisasi Indikator Filter
   bb_handle = iBands(_Symbol, InpFilterTimeFrame, InpBBPeriod, 0, InpBBDeviation, PRICE_CLOSE);
   if(bb_handle == INVALID_HANDLE) { Print("Gagal memuat indikator BB"); return(INIT_FAILED); }

   adx_handle = iADX(_Symbol, InpADXTimeFrame, InpADXPeriod);
   if(adx_handle == INVALID_HANDLE) { Print("Gagal memuat indikator ADX"); return(INIT_FAILED); }

   if(InpUsePostTrendWindow || InpTrendFollowOnly)
     {
      // Instance untuk logika EA: di timeframe filter, tanpa gambar (hanya buffer dibaca)
      td_handle = CreateDetector(InpFilterTimeFrame, false);
      if(td_handle == INVALID_HANDLE)
        {
         Print("Gagal memuat Trend Detector dari resource EA (", GetLastError(), ")");
         return(INIT_FAILED);
        }

      // Instance untuk TAMPILAN di chart (zona entry, warna tren, panel), parameter sama.
      // Hanya jika timeframe chart = timeframe filter (agar yang terlihat = yang dipakai EA)
      // dan belum ada Trend Detector yang dipasang manual di chart ini.
      if(InpShowDetectorOnChart)
        {
         if(_Period != InpFilterTimeFrame)
            Print("Trend Detector tidak ditampilkan: timeframe chart (", EnumToString(_Period),
                  ") berbeda dengan InpFilterTimeFrame (", EnumToString(InpFilterTimeFrame), ")");
         else if(ChartHasDetector())
            Print("Trend Detector sudah terpasang manual di chart ini: pastikan inputnya sama dengan InpTD_*");
         else
           {
            td_vis_handle = CreateDetector(PERIOD_CURRENT, true);
            if(td_vis_handle != INVALID_HANDLE && ChartIndicatorAdd(0, 0, td_vis_handle))
               td_vis_added = true;
            else
               Print("Gagal menampilkan Trend Detector di chart (", GetLastError(), ")");
           }
        }
     }

   return(INIT_SUCCEEDED);
  }

// --- FUNGSI DEINISIALISASI ---
void OnDeinit(const int reason)
  {
   if(td_vis_added) ChartIndicatorDelete(0, 0, "Trend Detector");
   if(td_vis_handle != INVALID_HANDLE) IndicatorRelease(td_vis_handle);
   if(td_handle != INVALID_HANDLE) IndicatorRelease(td_handle);
   td_vis_added = false; td_vis_handle = INVALID_HANDLE; td_handle = INVALID_HANDLE;
  }

// --- BUAT INSTANCE TREND DETECTOR (dari resource yang ditanam di EA) ---
// Parameter dikirim sesuai URUTAN input indikator.
// PENTING: setiap baris "input group" di indikator DIHITUNG sebagai parameter
// oleh iCustom -> diisi string kosong "" di posisinya. Tanpa ini semua nilai
// bergeser dan indikator menolak start ("Input tidak valid").
// visual = false: zona & panel tidak digambar, auto-refresh mati (untuk logika EA).
// visual = true : zona, panel & auto-refresh aktif (untuk ditampilkan di chart).
int CreateDetector(ENUM_TIMEFRAMES tf, bool visual)
  {
   return iCustom(_Symbol, tf, TD_RESOURCE,
                  "",                                                // group ARAH
                  InpTD_ERPeriod, InpTD_DIPeriod,
                  "",                                                // group A. TREN BERARAH
                  InpTD_EREnter, InpTD_DIEnter, InpTD_MinMove,
                  "",                                                // group B. IMPULS
                  InpTD_ImpulseMove, InpTD_ImpulseMin,
                  "",                                                // group C. TREN PELAN
                  InpTD_SlowMove, InpTD_SlowMin,
                  "",                                                // group REVERSAL
                  InpTD_ReversalPct, InpTD_ReboundGuardMin,
                  "",                                                // group TREN BERHENTI
                  InpTD_ExitNoNewMin, InpTD_ExitRangePct,
                  "",                                                // group ZONA ENTRY
                  visual, InpPostTrendWindowMin, (color)C'40,60,70',
                  "",                                                // group TAMPILAN
                  (color)clrDodgerBlue, (color)clrOrange, (color)clrYellow, false,
                  visual, (color)clrWhite,
                  visual);
  }

// --- CEK APAKAH TREND DETECTOR SUDAH ADA DI CHART (dipasang manual) ---
bool ChartHasDetector()
  {
   int total = ChartIndicatorsTotal(0, 0);
   for(int k = 0; k < total; k++)
      if(StringFind(ChartIndicatorName(0, 0, k), "Trend Detector") >= 0) return true;
   return false;
  }

// --- FUNGSI UTAMA (BERJALAN SETIAP TICK HARGA) ---
void OnTick()
  {
   int buy_count = 0, sell_count = 0;
   double sum_buy_volume = 0, sum_buy_value = 0, sum_sell_volume = 0, sum_sell_value = 0;
   double last_buy_price = 0, last_sell_price = 0, initial_buy_lot = 0, initial_sell_lot = 0;
   double floating_buy = 0, floating_sell = 0;
   datetime latest_buy_time = 0, latest_sell_time = 0, oldest_buy_time = 0, oldest_sell_time = 0;
   
   // --- MEMBACA POSISI TERBUKA ---
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong ticket = PositionGetTicket(i);
      if(PositionGetString(POSITION_SYMBOL) == _Symbol && (PositionGetInteger(POSITION_MAGIC) == 0 || PositionGetInteger(POSITION_MAGIC) == InpMagicNumber))
        {
         long type = PositionGetInteger(POSITION_TYPE);
         double price = PositionGetDouble(POSITION_PRICE_OPEN), vol = PositionGetDouble(POSITION_VOLUME);
         datetime time = (datetime)PositionGetInteger(POSITION_TIME);
         
         if(type == POSITION_TYPE_BUY)
           {
            floating_buy += PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
            buy_count++; sum_buy_volume += vol; sum_buy_value += (price * vol);
            if(time >= latest_buy_time) { latest_buy_time = time; last_buy_price = price; }
            if(oldest_buy_time == 0 || time < oldest_buy_time) { oldest_buy_time = time; initial_buy_lot = vol; }
           }
         else if(type == POSITION_TYPE_SELL)
           {
            floating_sell += PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
            sell_count++; sum_sell_volume += vol; sum_sell_value += (price * vol);
            if(time >= latest_sell_time) { latest_sell_time = time; last_sell_price = price; }
            if(oldest_sell_time == 0 || time < oldest_sell_time) { oldest_sell_time = time; initial_sell_lot = vol; }
           }
        }
     }
     
   // --- LANJUTKAN PENUTUPAN BASKET YANG TERTUNDA (dari tick sebelumnya) ---
   if(closing_sell)
     {
      if(sell_count == 0) closing_sell = false;
      else CloseAll(POSITION_TYPE_SELL);
     }
   if(closing_buy)
     {
      if(buy_count == 0) closing_buy = false;
      else CloseAll(POSITION_TYPE_BUY);
     }

   // --- FILTER SIDEWAYS (BB Width % + Efficiency Ratio + ADX) ---
   UpdateSidewaysFilter();
   bool is_sideways = (filter_bb_ok && filter_er_ok && filter_adx_ok);
   
   // --- LOGIKA OPEN AWAL (PERTAMA KALI) ---
   bool is_trading_time = IsTradingTime();
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID), ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);

   // Zona entry: harga harus berjarak minimal InpBBZonePct dari kedua tepi BB
   double bb_width   = filter_bb_upper - filter_bb_lower;
   double zone_upper = filter_bb_upper - bb_width * InpBBZonePct / 100.0;
   double zone_lower = filter_bb_lower + bb_width * InpBBZonePct / 100.0;
   bool   zone_ready = (bb_width > 0);

   bool sell_zone_ok = zone_ready && bid <= zone_upper && bid >= zone_lower;
   bool buy_zone_ok  = zone_ready && ask <= zone_upper && ask >= zone_lower;
   if(InpDirectionalZone)
     {
      sell_zone_ok = sell_zone_ok && bid >= filter_bb_middle;
      buy_zone_ok  = buy_zone_ok  && ask <= filter_bb_middle;
     }

   // Filter spread & news (hanya untuk entry awal)
   double spread = ask - bid;
   bool spread_ok = (InpMaxSpread <= 0 || spread <= InpMaxSpread);

   UpdateNewsFilter();
   bool in_blackout = IsManualBlackout();
   bool news_ok = !InpUseNewsFilter || (!news_active && !in_blackout);

   // Guard intra-candle (dicek tiap tick): filter sideways hanya menilai candle
   // yang sudah tertutup, sehingga breakout di tengah candle berjalan tidak
   // terlihat sampai 15 menit kemudian. Guard ini menutup celah itu: jika range
   // candle filter yang SEDANG berjalan sudah melebihi X% lebar BB, market
   // sedang bergerak cepat -> entry awal ditahan sampai candle selesai dan
   // filter menilai ulang. Averaging tidak terpengaruh.
   double intra_range = iHigh(_Symbol, InpFilterTimeFrame, 0) - iLow(_Symbol, InpFilterTimeFrame, 0);
   double intra_max   = bb_width * InpMaxIntraRangePct / 100.0;
   bool   intra_ok    = !InpUseIntraGuard || !zone_ready || (intra_range <= intra_max);

   // Trend Detector: status tren, zona entry, arah tren terakhir (candle filter
   // tertutup terakhir). Data tidak siap -> td_ok = false -> entry ditahan.
   bool td_ok = false;
   int  td_state = 0, td_last_dir = 0, window_left = 0;
   if(td_handle != INVALID_HANDLE && BarsCalculated(td_handle) > 0)
     {
      double b_state[], b_zone[], b_dir[];
      if(CopyBuffer(td_handle, 12, 1, 1, b_state) == 1 &&
         CopyBuffer(td_handle, 13, 1, 1, b_zone)  == 1 &&
         CopyBuffer(td_handle, 14, 1, 1, b_dir)   == 1)
        {
         td_ok       = true;
         td_state    = (int)b_state[0];
         td_last_dir = (int)b_dir[0];
         if(td_state == 0 && b_zone[0] > 0)
            window_left = (int)((datetime)(long)b_zone[0] - TimeCurrent());
        }
     }

   // Jendela pasca-tren: entry awal hanya di zona entry Trend Detector. Averaging tidak terpengaruh.
   bool window_ok = !InpUsePostTrendWindow || (td_ok && td_state == 0 && window_left > 0);

   // Opsi searah tren: setelah tren turun hanya Sell, setelah tren naik hanya Buy
   bool sell_dir_ok = !InpTrendFollowOnly || (td_ok && td_last_dir == -1);
   bool buy_dir_ok  = !InpTrendFollowOnly || (td_ok && td_last_dir == 1);

   // Filter akhir pekan: tanpa entry awal Jumat malam s.d. market tutup
   bool weekend_ok = !InpUseWeekendFilter || !IsWeekendBlock();

   // Filter sideways lama (ER/BB/DI candle tertutup) bertentangan dengan zona entry:
   // tepat setelah tren berhenti ER(20) masih tinggi -> default nonaktif, diganti zona.
   bool sideways_ok = !InpUseSidewaysFilter || is_sideways;

   bool entry_allowed = is_trading_time && sideways_ok && spread_ok && news_ok && intra_ok && window_ok && weekend_ok;

   if(sell_count == 0 && !closing_sell && entry_allowed && sell_zone_ok && sell_dir_ok)
     {
      if(!trade.Sell(CalculateLot(InpInitialLot), _Symbol, bid, 0, 0, "First Auto Sell"))
         Print("Gagal First Auto Sell: ", trade.ResultRetcode(), " - ", trade.ResultRetcodeDescription());
     }

   if(buy_count == 0 && !closing_buy && entry_allowed && buy_zone_ok && buy_dir_ok)
     {
      if(!trade.Buy(CalculateLot(InpInitialLot), _Symbol, ask, 0, 0, "First Auto Buy"))
         Print("Gagal First Auto Buy: ", trade.ResultRetcode(), " - ", trade.ResultRetcodeDescription());
     }

   // --- DASHBOARD LAYAR ---
   string tf_filter = EnumToString(InpFilterTimeFrame);
   string tf_adx    = EnumToString(InpADXTimeFrame);

   // Dashboard dibuat sepadat mungkin: Comment() tidak bisa scroll, teks yang
   // terlalu panjang terpotong di bawah chart. Target <= 14 baris.
   string dashboard = "=== EA AVG MARTINGALE v4.51 | " + TimeToString(TimeCurrent(), TIME_DATE|TIME_MINUTES) + " | Sesi: " + (InpUseSessionFilter ? (string)(is_trading_time ? "ON" : "OFF") : "24JAM") + " ===\n";
   dashboard += "Bid " + DoubleToString(bid, _Digits) + " | Ask " + DoubleToString(ask, _Digits) + " | Spread " + DoubleToString(spread, _Digits) + (InpMaxSpread > 0 ? "/" + DoubleToString(InpMaxSpread, _Digits) + " " + (spread_ok ? "[OK]" : "[X]") : " (off)") + "\n";

   if(!InpUseNewsFilter)
      dashboard += "News: nonaktif\n";
   else
     {
      string news_line = "News: ";
      if(news_active)
         news_line += "[X] " + news_active_name + " @ " + TimeToString(news_active_time, TIME_MINUTES);
      else
         news_line += (news_calendar_ok ? "[OK]" : "[kalender off]");
      news_line += " | Blackout " + (in_blackout ? "[X AKTIF]" : "[OK]");
      if(!news_active && news_calendar_ok && news_next_time > 0)
         news_line += " | Next: " + news_next_name + " @ " + TimeToString(news_next_time, TIME_MINUTES);
      dashboard += news_line + "\n";
     }

   dashboard += "--- FILTER " + tf_filter + " (upd " + TimeToString(filter_last_bar, TIME_MINUTES) + ") ---\n";
   dashboard += "[1] BB(" + IntegerToString(InpBBPeriod) + "," + DoubleToString(InpBBDeviation, 1) + ") " + DoubleToString(filter_bb_lower, _Digits) + " / " + DoubleToString(filter_bb_middle, _Digits) + " / " + DoubleToString(filter_bb_upper, _Digits) + " | Lebar " + DoubleToString(filter_bb_width_pct, 3) + "%/" + DoubleToString(InpMaxBBWidthPct, 2) + "% " + (filter_bb_ok ? "[OK]" : "[X]") + "\n";
   dashboard += "[2] ER(" + IntegerToString(InpERPeriod) + ") " + DoubleToString(filter_er, 3) + "/" + DoubleToString(InpMaxER, 2) + " " + (filter_er_ok ? "[OK]" : "[X]") + " | [3] DI " + DoubleToString(filter_di_spread, 1) + "/" + DoubleToString(InpMaxDISpread, 1) + " (" + (filter_di_plus > filter_di_minus ? "NAIK" : "TURUN") + ") | ADX " + DoubleToString(filter_adx, 1) + " " + (filter_adx_rising ? "naik3x" : (filter_adx_falling ? "turun3x" : "datar")) + " " + (filter_adx_ok ? "[OK]" : "[X]") + "\n";
   if(InpUseSidewaysFilter)
      dashboard += ">> " + (string)(is_sideways ? "SIDEWAYS - Entry Diizinkan" : "TRENDING - Entry Ditahan");
   else
      dashboard += ">> Filter sideways [1-3]: info saja (tidak menahan entry)";
   if(InpUseIntraGuard)
      dashboard += " | Guard " + DoubleToString(intra_range, _Digits) + "/" + DoubleToString(intra_max, _Digits) + " " + (intra_ok ? "[OK]" : "[X DITAHAN]");
   dashboard += "\n";

   // Baris Trend Detector + akhir pekan
   if(td_handle != INVALID_HANDLE)
     {
      string td_line = "Detector: ";
      if(!td_ok)
         td_line += "[X data belum siap - entry ditahan]";
      else
        {
         td_line += (td_state == 1 ? "TREN NAIK" : (td_state == -1 ? "TREN TURUN" : "SIDEWAYS"));
         td_line += " | tren terakhir " + (td_last_dir == 1 ? "NAIK" : (td_last_dir == -1 ? "TURUN" : "-"));
         if(InpUsePostTrendWindow)
            td_line += " | Zona " + (window_ok ? "[OK sisa " + IntegerToString((window_left + 59) / 60) + "m]" :
                       (td_state != 0 ? "[X tren berjalan]" : "[X tidak aktif]"));
         if(InpTrendFollowOnly)
            td_line += " | Searah: " + (td_last_dir == -1 ? "SELL" : (td_last_dir == 1 ? "BUY" : "-"));
        }
      dashboard += td_line;
     }
   if(InpUseWeekendFilter)
      dashboard += (td_handle != INVALID_HANDLE ? " | " : "") + string("Weekend ") + (weekend_ok ? "[OK]" : "[X JUMAT MALAM]");
   if(td_handle != INVALID_HANDLE || InpUseWeekendFilter)
      dashboard += "\n";
   dashboard += "Zona " + DoubleToString(zone_lower, _Digits) + " - " + DoubleToString(zone_upper, _Digits) + " | Harga " + (bb_width > 0 ? DoubleToString((bid - filter_bb_lower) / bb_width * 100.0, 1) + "%" : "-") + " | Sell " + (sell_zone_ok ? "[OK]" : "[X]") + " Buy " + (buy_zone_ok ? "[OK]" : "[X]") + "\n";
   
   // --- AVERAGING & TAKE PROFIT LOGIC (SELL) ---
   if(sell_count > 0 && sum_sell_volume > 0)
     {
      double bep = sum_sell_value / sum_sell_volume;
      double tp;
      string tp_mode_sell = "";

      // Logika Penentuan Take Profit SELL
      if(sell_count == 1)
        {
         tp = bep - InpTakeProfitSingle;
         tp_mode_sell = "Single";
        }
      else
        {
         tp = bep - InpTakeProfitBEP;
         tp_mode_sell = "Avg BEP";
        }

      double next_sell_price = last_sell_price + InpGridDistance;

      dashboard += "SELL " + IntegerToString(sell_count) + "/" + IntegerToString(InpMaxPositions) + " | Lot " + DoubleToString(sum_sell_volume, 2) + " | Float $" + DoubleToString(floating_sell, 2) + " (" + tp_mode_sell + ")" + (closing_sell ? " [MENUTUP SEMUA...]" : "") + "\n";
      dashboard += "   Next " + DoubleToString(next_sell_price, _Digits) + " | BEP " + DoubleToString(bep, _Digits) + " | TP " + DoubleToString(tp, _Digits) + "\n";

      // Buka Posisi Martingale Baru
      if(sell_count < InpMaxPositions && !closing_sell && last_sell_price > 0 && bid >= next_sell_price)
        {
         double new_lot = CalculateLot(initial_sell_lot * MathPow(InpLotMultiplier, sell_count));
         if(!trade.Sell(new_lot, _Symbol, bid, 0, 0, "Auto Averaging Sell"))
            Print("Gagal Averaging Sell: ", trade.ResultRetcode(), " - ", trade.ResultRetcodeDescription());
        }
      if(ask <= tp && tp > 0 && !closing_sell)
        {
         closing_sell = true; // kunci keputusan TP: terus ditutup walau harga bergerak
         CloseAll(POSITION_TYPE_SELL);
        }
     }
     
   // --- AVERAGING & TAKE PROFIT LOGIC (BUY) ---
   if(buy_count > 0 && sum_buy_volume > 0)
     {
      double bep = sum_buy_value / sum_buy_volume;
      double tp;
      string tp_mode_buy = "";

      // Logika Penentuan Take Profit BUY
      if(buy_count == 1)
        {
         tp = bep + InpTakeProfitSingle;
         tp_mode_buy = "Single";
        }
      else
        {
         tp = bep + InpTakeProfitBEP;
         tp_mode_buy = "Avg BEP";
        }

      double next_buy_price = last_buy_price - InpGridDistance;

      dashboard += "BUY  " + IntegerToString(buy_count) + "/" + IntegerToString(InpMaxPositions) + " | Lot " + DoubleToString(sum_buy_volume, 2) + " | Float $" + DoubleToString(floating_buy, 2) + " (" + tp_mode_buy + ")" + (closing_buy ? " [MENUTUP SEMUA...]" : "") + "\n";
      dashboard += "   Next " + DoubleToString(next_buy_price, _Digits) + " | BEP " + DoubleToString(bep, _Digits) + " | TP " + DoubleToString(tp, _Digits) + "\n";

      // Buka Posisi Martingale Baru
      if(buy_count < InpMaxPositions && !closing_buy && last_buy_price > 0 && ask <= next_buy_price)
        {
         double new_lot = CalculateLot(initial_buy_lot * MathPow(InpLotMultiplier, buy_count));
         if(!trade.Buy(new_lot, _Symbol, ask, 0, 0, "Auto Averaging Buy"))
            Print("Gagal Averaging Buy: ", trade.ResultRetcode(), " - ", trade.ResultRetcodeDescription());
        }
      if(bid >= tp && tp > 0 && !closing_buy)
        {
         closing_buy = true; // kunci keputusan TP: terus ditutup walau harga bergerak
         CloseAll(POSITION_TYPE_BUY);
        }
     }
     
   // Dashboard: live = tiap tick. Strategy Tester tanpa visualisasi = tidak
   // digambar (tidak terlihat). Tester visual = maks 4x per detik (mempercepat).
   bool in_tester = (bool)MQLInfoInteger(MQL_TESTER);
   bool visual    = (bool)MQLInfoInteger(MQL_VISUAL_MODE);
   if(!in_tester)
      Comment(dashboard);
   else if(visual)
     {
      static ulong last_dash_ms = 0;
      ulong now_ms = GetTickCount64();
      if(now_ms - last_dash_ms >= 250) { Comment(dashboard); last_dash_ms = now_ms; }
     }
  }

// --- FUNGSI FILTER SIDEWAYS (dihitung ulang hanya saat candle baru) ---
// Semua nilai memakai candle yang sudah tertutup (shift 1) agar stabil.
// Jika data belum siap, cache lama dipertahankan dan dicoba lagi tick berikutnya.
void UpdateSidewaysFilter()
  {
   datetime current_bar = iTime(_Symbol, InpFilterTimeFrame, 0);
   if(current_bar == 0 || current_bar == filter_last_bar) return;

   FilterSnap s;
   if(!ComputeSidewaysFilter(current_bar, s)) return;

   // Semua data berhasil diambil: perbarui cache
   filter_bb_upper     = s.bb_upper;
   filter_bb_middle    = s.bb_middle;
   filter_bb_lower     = s.bb_lower;
   filter_bb_width_pct = s.bb_width_pct;
   filter_er_net       = s.er_net;
   filter_er_total     = s.er_total;
   filter_er           = s.er;
   filter_adx          = s.adx;
   filter_di_plus      = s.di_plus;
   filter_di_minus     = s.di_minus;
   filter_di_spread    = s.di_spread;
   filter_adx_rising   = s.adx_rising;
   filter_adx_falling  = s.adx_falling;
   filter_bb_ok        = s.bb_ok;
   filter_er_ok        = s.er_ok;
   filter_adx_ok       = s.adx_ok;

   filter_last_bar = current_bar;
  }

// --- HITUNG 3 FILTER SIDEWAYS SEPERTI YANG TERLIHAT PADA WAKTU eval_time ---
// eval_time = waktu open sebuah candle InpFilterTimeFrame; yang dinilai adalah
// candle yang tertutup tepat sebelum waktu itu (untuk candle berjalan: shift 1).
// Dipakai untuk evaluasi live dan untuk penelusuran histori saat EA start.
bool ComputeSidewaysFilter(datetime eval_time, FilterSnap &s)
  {
   int fs = iBarShift(_Symbol, InpFilterTimeFrame, eval_time, false) + 1;
   int as = iBarShift(_Symbol, InpADXTimeFrame,    eval_time, false) + 1;
   if(fs < 1 || as < 1) return false;

   // 1. Lebar Bollinger Bands relatif terhadap harga tengah (%)
   double upper[], middle[], lower[];
   if(CopyBuffer(bb_handle, 0, fs, 1, middle) <= 0 ||
      CopyBuffer(bb_handle, 1, fs, 1, upper)  <= 0 ||
      CopyBuffer(bb_handle, 2, fs, 1, lower)  <= 0 ||
      middle[0] <= 0) return false;

   // 2. Kaufman Efficiency Ratio: jarak bersih / total jarak yang ditempuh
   double close[];
   ArraySetAsSeries(close, true);
   if(CopyClose(_Symbol, InpFilterTimeFrame, fs, InpERPeriod + 1, close) < InpERPeriod + 1) return false;

   double net_move = MathAbs(close[0] - close[InpERPeriod]);
   double total_move = 0.0;
   for(int i = 0; i < InpERPeriod; i++)
      total_move += MathAbs(close[i] - close[i + 1]);

   // 3. ADX pada timeframe konteks (buffer 0 = ADX, 1 = +DI, 2 = -DI)
   //    ADX diambil 4 candle untuk mendeteksi arah (naik/turun 3 candle berturut)
   double adx[], di_plus[], di_minus[];
   ArraySetAsSeries(adx, true);
   if(CopyBuffer(adx_handle, 0, as, 4, adx)      < 4  ||
      CopyBuffer(adx_handle, 1, as, 1, di_plus)  <= 0 ||
      CopyBuffer(adx_handle, 2, as, 1, di_minus) <= 0) return false;

   s.bb_upper     = upper[0];
   s.bb_middle    = middle[0];
   s.bb_lower     = lower[0];
   s.bb_width_pct = (upper[0] - lower[0]) / middle[0] * 100.0;
   s.er_net       = net_move;
   s.er_total     = total_move;
   s.er           = (total_move > 0) ? net_move / total_move : 0.0;
   s.adx          = adx[0];
   s.di_plus      = di_plus[0];
   s.di_minus     = di_minus[0];
   s.di_spread    = MathAbs(di_plus[0] - di_minus[0]);
   s.adx_rising   = (adx[0] > adx[1] && adx[1] > adx[2] && adx[2] > adx[3]);
   s.adx_falling  = (adx[0] < adx[1] && adx[1] < adx[2] && adx[2] < adx[3]);

   s.bb_ok = (s.bb_width_pct < InpMaxBBWidthPct);
   s.er_ok = (s.er < InpMaxER);

   // Kondisi utama: DI spread kecil (responsif, smoothing tunggal).
   // Rem tambahan: ADX sedang membangun tren (naik 3 candle berturut di atas floor) -> tolak.
   bool adx_building_trend = (s.adx_rising && s.adx > InpADXRiseFloor);
   s.adx_ok = (s.di_spread < InpMaxDISpread) && !adx_building_trend;

   s.sideways = (s.bb_ok && s.er_ok && s.adx_ok);
   return true;
  }

// --- FUNGSI FILTER AKHIR PEKAN (WIB) ---
// true = entry awal ditahan: Jumat mulai InpFridayStopWIB, seluruh Sabtu
// (market tutup Sabtu dini hari WIB) dan Minggu.
bool IsWeekendBlock()
  {
   MqlDateTime dt;
   TimeToStruct(TimeGMT() + 25200, dt);
   int now_min = dt.hour * 60 + dt.min;
   if(dt.day_of_week == 5 && now_min >= friday_stop_min) return true;   // Jumat malam
   if(dt.day_of_week == 6 || dt.day_of_week == 0) return true;          // Sabtu / Minggu
   return false;
  }

// --- FUNGSI FILTER NEWS: cek kalender ekonomi MT5 (refresh tiap 60 detik) ---
// Kalender tidak tersedia di strategy tester; saat itu hanya blackout manual yang bekerja.
void UpdateNewsFilter()
  {
   if(!InpUseNewsFilter) return;

   datetime now = TimeCurrent();
   if(news_last_check > 0 && now - news_last_check < 60) return;
   news_last_check = now;

   news_active = false;
   news_active_name = ""; news_active_time = 0;
   news_next_name = "";   news_next_time = 0;

   if(MQLInfoInteger(MQL_TESTER)) { news_calendar_ok = false; return; }

   string currencies[];
   int n_cur = StringSplit(InpNewsCurrencies, ',', currencies);
   if(n_cur <= 0) { news_calendar_ok = false; return; }

   datetime from = now - InpNewsMinutesAfter * 60;
   datetime to   = now + 24 * 3600;
   bool any_ok = false;

   for(int c = 0; c < n_cur; c++)
     {
      string cur = currencies[c];
      StringTrimLeft(cur); StringTrimRight(cur);
      if(cur == "") continue;

      MqlCalendarValue values[];
      if(!CalendarValueHistory(values, from, to, NULL, cur)) continue;
      any_ok = true;

      for(int i = 0; i < ArraySize(values); i++)
        {
         MqlCalendarEvent ev;
         if(!CalendarEventById(values[i].event_id, ev)) continue;

         bool important = (ev.importance == CALENDAR_IMPORTANCE_HIGH) ||
                          (!InpNewsHighOnly && ev.importance == CALENDAR_IMPORTANCE_MODERATE);
         if(!important) continue;

         datetime t = values[i].time;

         // Sedang dalam jendela larangan sebuah berita
         if(t - InpNewsMinutesBefore * 60 <= now && now <= t + InpNewsMinutesAfter * 60)
           {
            if(!news_active || t < news_active_time)
              { news_active = true; news_active_time = t; news_active_name = cur + " " + ev.name; }
           }
         // Berita berikutnya (untuk dashboard)
         else if(t > now && (news_next_time == 0 || t < news_next_time))
           { news_next_time = t; news_next_name = cur + " " + ev.name; }
        }
     }

   news_calendar_ok = any_ok;
  }

// --- FUNGSI PARSE JENDELA BLACKOUT "HH:MM-HH:MM" ---
void ParseBlackout(string window, int idx)
  {
   blackout_start[idx] = -1; blackout_end[idx] = -1;
   string parts[];
   if(StringSplit(window, '-', parts) != 2) return;
   StringTrimLeft(parts[0]); StringTrimRight(parts[0]);
   StringTrimLeft(parts[1]); StringTrimRight(parts[1]);
   if(parts[0] == "" || parts[1] == "") return;
   blackout_start[idx] = TimeToMinutes(parts[0]);
   blackout_end[idx]   = TimeToMinutes(parts[1]);
  }

// --- FUNGSI CEK BLACKOUT MANUAL (WIB) ---
bool IsManualBlackout()
  {
   int current_min = CurrentMinuteWIB();
   for(int i = 0; i < 3; i++)
     {
      if(blackout_start[i] < 0) continue;
      if(CheckSession(current_min, blackout_start[i], blackout_end[i])) return true;
     }
   return false;
  }

// --- FUNGSI MENIT SAAT INI DALAM WIB (GMT+7) ---
int CurrentMinuteWIB()
  {
   MqlDateTime dt;
   TimeToStruct(TimeGMT() + 25200, dt);
   return dt.hour * 60 + dt.min;
  }

// --- FUNGSI KONVERSI WAKTU ---
int TimeToMinutes(string time_str)
  {
   string arr[];
   if(StringSplit(time_str, ':', arr) == 2)
     {
      return (int)StringToInteger(arr[0]) * 60 + (int)StringToInteger(arr[1]);
     }
   return 0;
  }

// --- FUNGSI CEK SESI TRADING ---
bool CheckSession(int current_min, int start_min, int end_min)
  {
   if(start_min < end_min)
     {
      return (current_min >= start_min && current_min <= end_min);
     }
   else
     {
      return (current_min >= start_min || current_min <= end_min);
     }
  }

// --- FUNGSI VALIDASI WAKTU TRADING ---
bool IsTradingTime()
  {
   if(!InpUseSessionFilter) return true; // Mode 24 jam: semua waktu dianggap sesi aktif

   int current_min = CurrentMinuteWIB();

   if(InpUseAsia && CheckSession(current_min, AsiaStartMin, AsiaEndMin)) return true;
   if(InpUseEropa && CheckSession(current_min, EropaStartMin, EropaEndMin)) return true;
   if(InpUseUS && CheckSession(current_min, USStartMin, USEndMin)) return true;
   
   return false;
  }

// --- FUNGSI TUTUP SEMUA POSISI (TAKE PROFIT) ---
// Mode ASYNC: semua permintaan close dikirim sekaligus tanpa menunggu balasan
// server satu per satu, sehingga basket besar tertutup jauh lebih cepat.
// Konsekuensi: return true hanya berarti permintaan TERKIRIM, bukan tereksekusi.
// Jaring pengaman = flag closing_buy/closing_sell di OnTick: posisi yang ternyata
// masih hidup (ditolak/gagal di server) otomatis dikirim ulang tick berikutnya.
// Async hanya aktif di dalam fungsi ini; entry & averaging tetap sinkron.
void CloseAll(long pos_type)
  {
   trade.SetAsyncMode(true);

   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) == _Symbol)
        {
         if((PositionGetInteger(POSITION_MAGIC) == 0 || PositionGetInteger(POSITION_MAGIC) == InpMagicNumber) && PositionGetInteger(POSITION_TYPE) == pos_type)
           {
            if(!trade.PositionClose(ticket))
               Print("Gagal kirim close posisi #", ticket, ": ", trade.ResultRetcode(), " - ",
                     trade.ResultRetcodeDescription(), " (dicoba lagi tick berikutnya)");
           }
        }
     }

   trade.SetAsyncMode(false);
  }

// --- FUNGSI PERHITUNGAN LOT AMAN ---
double CalculateLot(double calc_lot)
  {
   double step = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   double final_lot = MathRound(calc_lot / step) * step;
   double min_lot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double max_lot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   
   return MathMax(min_lot, MathMin(final_lot, max_lot));
  }
//+------------------------------------------------------------------+
