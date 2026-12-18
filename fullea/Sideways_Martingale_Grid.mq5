//+------------------------------------------------------------------+
//|                                     Sideways_Martingale_Grid.mq5 |
//|   Versi 4.37 (Sideways ER/DI/BB + Kotak + Spread/News + MA Trend)|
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
//|    a. Efficiency Ratio = |close skrg - close N lalu| /           |
//|       jumlah |close[i] - close[i-1]| selama N candle             |
//|       di InpFilterTimeFrame, harus < InpMaxER                    |
//|       -> menolak harga yang bergerak lurus (tren pelan pun kena) |
//|    b. Arah tren di InpADXTimeFrame (default M15, periode 20      |
//|       -> cakupan ~5 jam, diperbarui tiap 15 menit):              |
//|       - |+DI - -DI| < InpMaxDISpread  (kondisi utama)            |
//|         DI hanya di-smoothing sekali -> jauh lebih responsif     |
//|         daripada ADX; spread kecil = tidak ada arah dominan      |
//|       - BUKAN (ADX naik 3 candle berturut DAN ADX >              |
//|         InpADXRiseFloor)  (rem: tren sedang membangun)           |
//|       Level ADX absolut TIDAK dipakai sebagai ambang karena      |
//|       lag-nya 2x periode: tinggi saat tren sudah usai, rendah    |
//|       saat tren baru mulai.                                      |
//|    c. Bollinger Band (InpUseBBFilter) di InpBBTimeFrame:         |
//|       - lebar pita (atas - bawah) candle tertutup terakhir       |
//|         dibagi rata-rata lebar InpBBWidthAvgPeriod candle        |
//|         sebelumnya harus <= InpBBMaxWidthRatio                   |
//|         -> pita yang sedang melebar = volatilitas meledak /      |
//|            tren baru mulai; pita datar/menyempit = sideways      |
//|       - lebar pita dibagi MEDIAN lebar InpBBBaselinePeriod       |
//|         candle sebelumnya (default 480 x M15 ~ 5 hari bursa)     |
//|         harus <= InpBBMaxBaselineRatio                           |
//|         -> pita yang LEBAR dibanding keadaan normal beberapa     |
//|            hari terakhir = pasar sedang volatile. Median dipakai |
//|            supaya lonjakan berita tidak menggeser ukuran normal. |
//|            InpBBBaselinePeriod = 0 mematikan syarat ini.         |
//|       - InpBBMaxWidth > 0: lebar pita (satuan harga) harus       |
//|         <= nilai ini (batas mutlak, 0 = tidak dipakai)           |
//|       - InpBBRequireInside: bid harus berada di antara pita      |
//|         bawah dan pita atas (dicek tiap tick, memakai pita       |
//|         candle tertutup terakhir)                                |
//|       Jika data pita belum siap, entry awal ditahan dulu.        |
//|                                                                  |
//| 3. ENTRY AWAL (dua arah, Buy dan Sell diperiksa terpisah)        |
//|    Buka Sell dgn InpInitialLot jika SEMUA terpenuhi:             |
//|      - belum ada posisi Sell                                     |
//|      - dalam sesi trading (Asia/Eropa/US, jam WIB); jika         |
//|        InpUseSessionFilter = false, syarat ini selalu terpenuhi  |
//|        (EA entry 24 jam)                                         |
//|      - market sideways (3 filter di langkah 2 lolos semua)       |
//|      - spread (ask - bid) <= InpMaxSpread (0 = tidak dicek)      |
//|      - tidak dalam jendela berita (lihat FILTER NEWS di bawah)   |
//|      - tidak dalam masa tahan breakout (lihat FILTER KOTAK)      |
//|      - tidak sedang menutup basket Sell (lihat langkah 5)        |
//|    Buka Buy dgn InpInitialLot jika SEMUA terpenuhi:              |
//|      - belum ada posisi Buy                                      |
//|      - dalam sesi trading                                        |
//|      - market sideways (3 filter di langkah 2 lolos semua)       |
//|      - spread <= InpMaxSpread                                    |
//|      - tidak dalam jendela berita                                |
//|      - tidak dalam masa tahan breakout                           |
//|      - tidak sedang menutup basket Buy (lihat langkah 5)         |
//|      - filter MA lolos (lihat FILTER MA di bawah)                |
//|    Buy dan Sell BISA terbuka bersamaan (hedging dua arah).       |
//|                                                                  |
//|    FILTER MA (InpUseMAFilter, dicek TIAP TICK, entry awal saja): |
//|    Buy awal hanya jika ask > MA(InpMAPeriod) di InpMATimeFrame   |
//|    (default MA50 M15, nilai MA candle berjalan / shift 0).       |
//|    InpMAFilterSell = true (default true): Sell awal              |
//|    hanya jika bid < MA. Averaging tidak terpengaruh filter ini.  |
//|    AREA MA (InpMAZoneDistance > 0, satuan harga): selama harga   |
//|    berada dalam jarak itu dari MA (MA - jarak s.d. MA + jarak),  |
//|    entry awal KEDUA arah ditahan, karena di dekat MA arah harga  |
//|    belum jelas dan sering bolak-balik menembus MA. Akibatnya     |
//|    Buy awal baru boleh saat bid > MA + jarak, Sell awal saat     |
//|    ask < MA - jarak. 0 = area tidak dipakai.                     |
//|                                                                  |
//|    FILTER KOTAK (InpUseBoxFilter, dicek TIAP TICK, entry awal    |
//|    saja) = peringatan dini tren mendadak:                        |
//|    Kotak = high tertinggi & low terendah InpBoxPeriod candle     |
//|    TERTUTUP di InpBoxTimeFrame (default 20 x M15 ~ 5 jam),       |
//|    dihitung ulang tiap candle baru. Breakout jika                |
//|      bid > atap + jarak  ATAU  bid < lantai - jarak,             |
//|    jarak = InpBoxBufferATR x ATR(InpBoxATRPeriod) candle         |
//|    tertutup terakhir. Sesudah breakout, entry awal KEDUA arah    |
//|    ditahan sampai akhir candle breakout + InpBoxCooldownBars     |
//|    candle; breakout baru memperpanjang masa tahan. Saat EA baru  |
//|    dipasang, candle-candle terakhir diperiksa ulang supaya masa  |
//|    tahan yang masih berlaku tidak hilang. Kotak digambar di      |
//|    chart (InpShowBox): persegi = kotak, garis putus = batas      |
//|    pemicu, panah = titik breakout. Averaging tidak terpengaruh.  |
//|                                                                  |
//|    FILTER NEWS (InpUseNewsFilter), dua lapis, cukup satu kena:   |
//|    a. Kalender ekonomi MT5: berita mata uang InpNewsCurrencies   |
//|       berdampak HIGH (atau HIGH+MODERATE jika InpNewsHighOnly =  |
//|       false). Entry ditahan dari InpNewsMinutesBefore sebelum    |
//|       sampai InpNewsMinutesAfter sesudah waktu berita. Dicek     |
//|       ulang tiap 60 detik. TIDAK tersedia di strategy tester.    |
//|    b. Blackout manual InpBlackout1..3 ("HH:MM-HH:MM", WIB):      |
//|       jendela tetap yang selalu berlaku, termasuk di tester.     |
//|       Default: 17:00-22:15 (data & sesi US) dan 02:00-09:00      |
//|       (rollover/swap & pasar tipis menjelang sesi Asia).         |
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
//|    status 3 filter sideways + kotak, status filter MA, tiap      |
//|    arah: jumlah posisi (+ tanda MENUTUP SEMUA saat penutupan     |
//|    basket berlangsung), total lot, floating, harga averaging     |
//|    berikutnya, BEP, dan target TP.                               |
//|                                                                  |
//| CATATAN:                                                         |
//| - Tidak ada Stop Loss. Risiko dibatasi hanya oleh InpMaxPositions|
//| - Semua satuan jarak (grid, TP, spread) dalam satuan HARGA       |
//|   mentah, bukan pips. ER tanpa satuan.                           |
//| - Waktu berita dari kalender memakai waktu SERVER broker;        |
//|   sesi dan blackout manual memakai WIB (GMT+7).                  |
//| - EA tidak bergantung pada timeframe chart; semua indikator      |
//|   memakai timeframe eksplisit dari input.                        |
//| - JEDA ANTI ORDER GANDA (InpOrderGuardSec): sesudah order entry  |
//|   awal / averaging terkirim, daftar posisi terminal bisa telat   |
//|   beberapa milidetik. Supaya tick berikutnya tidak mengirim      |
//|   order yang sama lagi, arah itu ditahan sampai jumlah posisinya |
//|   berubah (posisi baru terlihat) atau InpOrderGuardSec detik     |
//|   berlalu. Aturan grid & hitungan lot tidak berubah.             |
//| - Order entry & averaging dicek hasil eksekusinya. Order close   |
//|   dikirim ASYNC: yang dicek adalah keberhasilan kirim, eksekusi  |
//|   diverifikasi lewat scan posisi tick berikutnya (langkah 5).    |
//|   Semua kegagalan dicetak ke log Expert.                         |
//+------------------------------------------------------------------+
#property copyright "Strategi Trading"
#property link      "https://www.mql5.com"
#property version   "4.37"

#include <Trade\Trade.mqh>

//--- Input Parameters --- 
input group "=== SETTING LOT & GRID ==="
input double   InpInitialLot         = 0.01;
input double   InpGridDistance       = 2.5;     // Jarak Averaging
input int      InpMaxPositions       = 25;      // Maksimal Posisi Averaging
input double   InpTakeProfitSingle   = 1.0;
input double   InpTakeProfitBEP      = 1.0;     // TP BEP
input double   InpLotMultiplier      = 1.2;
input ulong    InpMagicNumber        = 88888;
input int      InpOrderGuardSec      = 5;       // Jeda anti order ganda (detik) sesudah order terkirim, 0 = nonaktif

input group "=== FILTER SIDEWAYS (dihitung per candle baru) ==="
input ENUM_TIMEFRAMES InpFilterTimeFrame = PERIOD_M15; // Timeframe Efficiency Ratio
input int      InpERPeriod           = 20;         // Periode Efficiency Ratio
input double   InpMaxER              = 0.4;        // Maks Efficiency Ratio (0=sideways, 1=trending)
input ENUM_TIMEFRAMES InpADXTimeFrame = PERIOD_M15; // Timeframe ADX/DI (konteks tren besar)
input int      InpADXPeriod          = 20;         // Periode ADX/DI (20 di M15 ~ cakupan 5 jam)
input double   InpMaxDISpread        = 14.0;       // Maks |+DI - -DI| (kecil = tidak ada arah dominan)
input double   InpADXRiseFloor       = 15.0;       // Rem: tolak jika ADX naik 3 candle berturut DAN ADX > nilai ini

input group "=== FILTER BOLLINGER BAND (sideways, entry awal saja) ==="
input bool            InpUseBBFilter      = true;        // Aktifkan filter Bollinger Band
input ENUM_TIMEFRAMES InpBBTimeFrame      = PERIOD_M15;  // Timeframe Bollinger Band
input int             InpBBPeriod         = 10;          // Periode Bollinger Band
input double          InpBBDeviation      = 2.0;         // Deviasi Bollinger Band
input int             InpBBWidthAvgPeriod = 25;          // Jumlah candle untuk rata-rata lebar pita
input double          InpBBMaxWidthRatio  = 1.2;         // Maks lebar pita / rata-rata lebar (>1 = pita melebar)
input int             InpBBBaselinePeriod = 480;         // Jumlah candle untuk lebar normal/median (480 x M15 ~ 5 hari), 0 = nonaktif
input double          InpBBMaxBaselineRatio = 1.5;       // Maks lebar pita / lebar normal (di atas ini = pita lebar, volatile)
input double          InpBBMaxWidth       = 0.0;         // Maks lebar pita mutlak (satuan harga), 0 = nonaktif
input bool            InpBBRequireInside  = true;        // true: harga harus di dalam pita (dicek tiap tick)

input group "=== FILTER BREAKOUT KOTAK (entry awal saja, dicek tiap tick) ==="
input bool            InpUseBoxFilter     = true;         // Tahan entry awal saat harga keluar dari kotak
input ENUM_TIMEFRAMES InpBoxTimeFrame     = PERIOD_M15;   // Timeframe kotak
input int             InpBoxPeriod        = 20;           // Jumlah candle tertutup pembentuk kotak (20 x M15 ~ 5 jam)
input double          InpBoxBufferATR     = 0.2;          // Jarak pengaman di luar kotak (x ATR), 0 = tanpa jarak
input int             InpBoxATRPeriod     = 14;           // Periode ATR untuk jarak pengaman
input int             InpBoxCooldownBars  = 4;            // Masa tahan: jumlah candle sesudah candle breakout
input bool            InpShowBox          = true;         // Gambar kotak di chart
input color           InpBoxColor         = clrDodgerBlue; // Warna kotak saat normal
input color           InpBoxColorHold     = clrOrangeRed;  // Warna kotak saat entry ditahan (breakout)

input group "=== AKTIVASI SESI TRADING ==="
input bool     InpUseSessionFilter   = true;     // true: entry hanya di sesi di bawah | false: entry 24 jam
input bool     InpUseAsia            = true;
input bool     InpUseEropa           = false;     
input bool     InpUseUS              = false;     
input string   InpAsiaStart          = "07:00";    // Sesi Asia/Tokyo buka (WIB), tetap sepanjang tahun
input string   InpAsiaEnd            = "16:00";    // Sesi Asia/Tokyo tutup (WIB)
input string   InpEropaStart         = "15:00";    // Sesi Eropa/London buka (WIB); musim panas 14:00
input string   InpEropaEnd           = "00:00";    // Sesi Eropa/London tutup (WIB); musim panas 23:00
input string   InpUSStart            = "20:00";    // Sesi US/New York buka (WIB); musim panas 19:00
input string   InpUSEnd              = "05:00";    // Sesi US/New York tutup (WIB); musim panas 04:00

input group "=== FILTER MA (entry awal saja) ==="
input bool            InpUseMAFilter  = true;        // true: Buy awal hanya jika harga di atas MA
input ENUM_TIMEFRAMES InpMATimeFrame  = PERIOD_M15;  // Timeframe MA
input int             InpMAPeriod     = 50;          // Periode MA
input ENUM_MA_METHOD  InpMAMethod     = MODE_SMA;    // Metode MA (SMA/EMA/SMMA/LWMA)
input bool            InpMAFilterSell = true;        // true: Sell awal juga hanya jika harga di bawah MA
input double          InpMAZoneDistance = 2.0;       // Area MA: tahan entry awal jika harga dalam jarak ini dari MA (satuan harga), 0 = nonaktif

input group "=== FILTER SPREAD ==="
input double   InpMaxSpread          = 0.4;      // Maks spread (satuan harga) untuk entry awal, 0 = nonaktif

input group "=== FILTER NEWS (Kalender Ekonomi MT5) ==="
input bool     InpUseNewsFilter      = true;     // Aktifkan filter berita
input string   InpNewsCurrencies     = "USD";    // Mata uang yang dipantau, pisahkan koma (mis. "USD,EUR")
input bool     InpNewsHighOnly       = true;     // true: hanya dampak tinggi | false: tinggi + sedang
input int      InpNewsMinutesBefore  = 30;       // Tahan entry X menit sebelum berita
input int      InpNewsMinutesAfter   = 120;       // Tahan entry X menit sesudah berita
input string   InpBlackout1          = "17:00-22:15"; // Jendela larangan manual WIB (cadangan, aktif juga di tester)
input string   InpBlackout2          = "02:00-09:00"; // Jendela larangan manual WIB
input string   InpBlackout3          = "";       // Jendela larangan manual WIB (kosong = tidak dipakai)

CTrade trade;

int AsiaStartMin, AsiaEndMin, EropaStartMin, EropaEndMin, USStartMin, USEndMin;
int adx_handle, ma_handle = INVALID_HANDLE;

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
double   filter_er = 0.0, filter_adx = 0.0;
double   filter_er_net = 0.0, filter_er_total = 0.0;
double   filter_di_plus = 0.0, filter_di_minus = 0.0, filter_di_spread = 0.0;
bool     filter_adx_rising = false, filter_adx_falling = false;
bool     filter_er_ok = false, filter_adx_ok = false;

// Cache filter Bollinger Band, diperbarui hanya saat candle InpBBTimeFrame baru
int      bb_handle = INVALID_HANDLE;
datetime bb_last_bar = 0;
double   bb_upper = 0.0, bb_lower = 0.0;
double   bb_width = 0.0, bb_width_avg = 0.0, bb_width_ratio = 0.0;
double   bb_width_base = 0.0, bb_base_ratio = 0.0;   // lebar normal (median) & rasionya
bool     bb_ready = false, bb_width_ok = false;      // bb_width_ok = gabungan 3 syarat lebar
bool     bb_open_ok = false, bb_base_ok = false, bb_abs_ok = false;

// Filter breakout kotak. Kotak dihitung ulang tiap candle InpBoxTimeFrame baru,
// breakout dicek tiap tick. box_hold_until = akhir masa tahan entry awal.
#define BOX_PREFIX "MTMG_BOX_"
int      atr_handle = INVALID_HANDLE;
datetime box_last_bar = 0, box_time_start = 0;
double   box_top = 0.0, box_bottom = 0.0, box_buffer = 0.0;
bool     box_ready = false;
datetime box_hold_until = 0, box_break_time = 0, box_mark_bar = 0;
int      box_break_dir = 0;            // 1 = tembus atap, -1 = tembus lantai
bool     box_can_draw = false, box_redraw = false, box_drawn_hold = false;
string   box_symbol = "";              // simbol pemilik data kotak di atas

// Status penutupan basket: TP sudah tersentuh tapi belum semua posisi tertutup.
// Selama flag aktif, EA terus mencoba menutup tiap tick (apa pun harganya)
// sampai arah tersebut kosong, dan entry/averaging arah itu ditahan.
bool closing_buy = false, closing_sell = false;

// Jeda anti order ganda (per arah): waktu kirim order terakhir (ms, 0 = tidak aktif)
// dan jumlah posisi arah itu saat order dikirim. Jeda lepas begitu jumlah posisi
// berubah atau InpOrderGuardSec detik berlalu.
ulong guard_ms_buy = 0, guard_ms_sell = 0;
int   guard_cnt_buy = 0, guard_cnt_sell = 0;
bool  guard_log_buy = false, guard_log_sell = false;

// --- FUNGSI INISIALISASI UTAMA ---
int OnInit()
  {
   trade.SetExpertMagicNumber(InpMagicNumber);
   trade.SetDeviationInPoints(50);
   
   AsiaStartMin = TimeToMinutes(InpAsiaStart); AsiaEndMin = TimeToMinutes(InpAsiaEnd);
   EropaStartMin = TimeToMinutes(InpEropaStart); EropaEndMin = TimeToMinutes(InpEropaEnd);
   USStartMin = TimeToMinutes(InpUSStart); USEndMin = TimeToMinutes(InpUSEnd);

   ParseBlackout(InpBlackout1, 0);
   ParseBlackout(InpBlackout2, 1);
   ParseBlackout(InpBlackout3, 2);

   // Inisialisasi Indikator Filter
   adx_handle = iADX(_Symbol, InpADXTimeFrame, InpADXPeriod);
   if(adx_handle == INVALID_HANDLE) { Print("Gagal memuat indikator ADX"); return(INIT_FAILED); }

   if(InpUseMAFilter)
     {
      ma_handle = iMA(_Symbol, InpMATimeFrame, InpMAPeriod, 0, InpMAMethod, PRICE_CLOSE);
      if(ma_handle == INVALID_HANDLE) { Print("Gagal memuat indikator MA"); return(INIT_FAILED); }
     }

   // Cache Bollinger dibuang tiap OnInit: saat input diganti, variabel global
   // tetap hidup, jadi tanpa ini nilai setelan lama terpakai sampai candle baru.
   bb_last_bar = 0; bb_ready = false; bb_width_ok = false;
   if(InpUseBBFilter)
     {
      if(InpBBPeriod < 2 || InpBBDeviation <= 0 || InpBBWidthAvgPeriod < 1 || InpBBMaxWidthRatio <= 0 ||
         InpBBBaselinePeriod < 0 || InpBBMaxBaselineRatio <= 0 || InpBBMaxWidth < 0)
        { Print("Input filter Bollinger tidak valid (periode >= 2, deviasi > 0, rata-rata >= 1, rasio > 0, lebar normal >= 0, maks lebar >= 0)"); return(INIT_PARAMETERS_INCORRECT); }
      bb_handle = iBands(_Symbol, InpBBTimeFrame, InpBBPeriod, 0, InpBBDeviation, PRICE_CLOSE);
      if(bb_handle == INVALID_HANDLE) { Print("Gagal memuat indikator Bollinger Band"); return(INIT_FAILED); }
     }

   if(InpUseBoxFilter)
     {
      if(InpBoxPeriod < 2 || InpBoxATRPeriod < 1 || InpBoxBufferATR < 0 || InpBoxCooldownBars < 0)
        { Print("Input filter kotak tidak valid (periode >= 2, ATR >= 1, jarak >= 0, masa tahan >= 0)"); return(INIT_PARAMETERS_INCORRECT); }
      atr_handle = iATR(_Symbol, InpBoxTimeFrame, InpBoxATRPeriod);
      if(atr_handle == INVALID_HANDLE) { Print("Gagal memuat indikator ATR"); return(INIT_FAILED); }
      // Di tester non-visual tidak ada chart: lewati semua operasi objek
      box_can_draw = InpShowBox && (!MQLInfoInteger(MQL_TESTER) || MQLInfoInteger(MQL_VISUAL_MODE));
     }

   // Saat timeframe/simbol chart atau input diganti, EA TIDAK dimuat ulang: variabel
   // global tetap hidup dan hanya OnDeinit + OnInit yang dipanggil. Maka gambar kotak
   // dipaksa digambar ulang, dan data kotak milik simbol lain dibuang.
   if(box_symbol != _Symbol)
     {
      ResetBoxState();
      ObjectsDeleteAll(0, BOX_PREFIX);
      box_symbol = _Symbol;
     }
   if(!box_can_draw) ObjectsDeleteAll(0, BOX_PREFIX);
   box_redraw = true;

   return(INIT_SUCCEEDED);
  }

// --- FUNGSI DEINISIALISASI ---
// Ganti timeframe/simbol chart: objek kotak dibiarkan (masa tahan tetap berlaku).
// Ganti input: kotak dihitung ulang dari awal dengan setelan baru.
// Selain itu (EA dilepas, terminal ditutup, dll.): objek kotak dibersihkan.
void OnDeinit(const int reason)
  {
   if(reason == REASON_CHARTCHANGE) return;
   if(reason == REASON_PARAMETERS) ResetBoxState();
   ObjectsDeleteAll(0, BOX_PREFIX);
  }

void ResetBoxState()
  {
   box_last_bar = 0; box_time_start = 0;
   box_top = 0.0; box_bottom = 0.0; box_buffer = 0.0;
   box_ready = false;
   box_hold_until = 0; box_break_time = 0; box_mark_bar = 0;
   box_break_dir = 0;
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
     
   // --- JEDA ANTI ORDER GANDA: order baru saja terkirim, posisinya belum terlihat ---
   bool guard_sell = OrderGuardActive(guard_ms_sell, guard_cnt_sell, sell_count);
   bool guard_buy  = OrderGuardActive(guard_ms_buy,  guard_cnt_buy,  buy_count);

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

   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID), ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);

   // --- FILTER SIDEWAYS (Efficiency Ratio + ADX/DI + Bollinger Band) ---
   // Bollinger: lebar pita tidak sedang melebar (per candle) dan harga di dalam
   // pita (per tick). Jika data pita belum siap, entry awal ditahan dulu.
   UpdateSidewaysFilter();
   UpdateBBFilter();
   bool bb_inside = !InpBBRequireInside || (bid >= bb_lower && bid <= bb_upper);
   bool bb_ok     = !InpUseBBFilter || (bb_ready && bb_width_ok && bb_inside);
   bool is_sideways = (filter_er_ok && filter_adx_ok && bb_ok);

   // --- LOGIKA OPEN AWAL (PERTAMA KALI) ---
   bool is_trading_time = IsTradingTime();

   // Filter spread & news (hanya untuk entry awal)
   double spread = ask - bid;
   bool spread_ok = (InpMaxSpread <= 0 || spread <= InpMaxSpread);

   UpdateNewsFilter();
   bool in_blackout = IsManualBlackout();
   bool news_ok = !InpUseNewsFilter || (!news_active && !in_blackout);

   // Filter breakout kotak (hanya entry awal): tahan selama masa tahan sesudah breakout.
   // Jika kotak belum siap (data belum ada), entry awal ditahan dulu.
   UpdateBoxFilter(bid);
   bool box_hold = (InpUseBoxFilter && TimeCurrent() < box_hold_until);
   bool box_ok   = !InpUseBoxFilter || (box_ready && !box_hold);
   DrawBox(box_hold);

   bool entry_allowed = is_trading_time && is_sideways && spread_ok && news_ok && box_ok;

   // Filter MA (hanya entry awal): Buy hanya di atas MA, Sell opsional hanya di bawah MA.
   // Jika data MA belum siap (ma_value = 0), entry yang difilter ditahan dulu.
   double ma_value = 0.0;
   if(InpUseMAFilter)
     {
      double ma_buf[1];
      if(CopyBuffer(ma_handle, 0, 0, 1, ma_buf) == 1) ma_value = ma_buf[0];
     }
   // Area MA: harga (rentang bid..ask) menyentuh pita MA +/- InpMAZoneDistance
   // -> entry awal kedua arah ditahan. Averaging tidak terpengaruh.
   bool ma_in_zone = InpUseMAFilter && InpMAZoneDistance > 0 && ma_value > 0 &&
                     bid <= ma_value + InpMAZoneDistance && ask >= ma_value - InpMAZoneDistance;
   bool ma_buy_ok  = (!InpUseMAFilter || (ma_value > 0 && ask > ma_value)) && !ma_in_zone;
   bool ma_sell_ok = (!InpUseMAFilter || !InpMAFilterSell || (ma_value > 0 && bid < ma_value)) && !ma_in_zone;

   if(sell_count == 0 && !closing_sell && entry_allowed && ma_sell_ok)
     {
      if(guard_sell) LogOrderGuard("First Auto Sell", guard_log_sell);
      else if(trade.Sell(CalculateLot(InpInitialLot), _Symbol, bid, 0, 0, "First Auto Sell"))
        { guard_ms_sell = GetTickCount64(); guard_cnt_sell = sell_count; guard_log_sell = false; }
      else
         Print("Gagal First Auto Sell: ", trade.ResultRetcode(), " - ", trade.ResultRetcodeDescription());
     }

   if(buy_count == 0 && !closing_buy && entry_allowed && ma_buy_ok)
     {
      if(guard_buy) LogOrderGuard("First Auto Buy", guard_log_buy);
      else if(trade.Buy(CalculateLot(InpInitialLot), _Symbol, ask, 0, 0, "First Auto Buy"))
        { guard_ms_buy = GetTickCount64(); guard_cnt_buy = buy_count; guard_log_buy = false; }
      else
         Print("Gagal First Auto Buy: ", trade.ResultRetcode(), " - ", trade.ResultRetcodeDescription());
     }

   // --- DASHBOARD LAYAR ---
   // Urutan baca: kesimpulan dulu, lalu satu syarat per baris. Tanda di depan baris:
   // [OK] lolos, [X] gagal, [--] dimatikan. Bagian yang gagal diberi [X] di belakangnya.
   // Comment() tidak bisa scroll, teks yang terlalu panjang terpotong di bawah
   // chart: target <= 14 baris (10 baris ini + 2 baris per arah yang punya posisi).
   bool can_buy  = entry_allowed && ma_buy_ok;
   bool can_sell = entry_allowed && ma_sell_ok;
   bool di_ok    = (filter_di_spread < InpMaxDISpread);
   bool adx_brake = (filter_adx_rising && filter_adx > InpADXRiseFloor);

   // Daftar penyebab posisi pertama ditahan, untuk baris kesimpulan
   string why = "";
   if(!is_trading_time) why += ", di luar jam trading";
   if(!news_ok)         why += ", ada berita";
   if(!spread_ok)       why += ", spread lebar";
   if(!filter_er_ok)    why += ", harga bergerak lurus";
   if(!filter_adx_ok)   why += ", arah terlalu kuat";
   if(!box_ok)          why += (box_ready ? ", harga tembus kotak" : ", data kotak belum siap");
   if(!bb_ok)           why += (!bb_ready ? ", data pita BB belum siap" : (!bb_width_ok ? ", pita BB lebar" : ", harga di luar pita BB"));
   if(ma_in_zone)       why += ", harga terlalu dekat MA";
   if(why == "" && !can_buy && !can_sell) why = (ma_value <= 0 ? ", data MA belum siap" : ", harga tepat di MA");
   if(why != "") why = StringSubstr(why, 2);

   string verdict;
   if(can_buy && can_sell) verdict = "BOLEH BUY & SELL";
   else if(can_buy)        verdict = "HANYA BUY (Sell ditahan: harga di atas MA)";
   else if(can_sell)       verdict = "HANYA SELL (Buy ditahan: harga di bawah MA)";
   else                    verdict = "DITAHAN | Sebab: " + why;

   string dashboard = "SIDEWAYS MARTINGALE GRID v4.37 | " + TimeToString(TimeCurrent(), TIME_DATE|TIME_MINUTES) + "\n";
   dashboard += ">> POSISI BARU: " + verdict + "\n";
   dashboard += "--- Syarat posisi PERTAMA (lanjutan martingale tidak ikut ditahan) ---\n";

   // Jam trading & berita
   string news_text;
   if(!InpUseNewsFilter)     news_text = "tidak dicek";
   else if(news_active)      news_text = news_active_name + " @ " + TimeToString(news_active_time, TIME_MINUTES) + " [X]";
   else if(in_blackout)      news_text = "jam larangan manual aktif [X]";
   else if(!news_calendar_ok) news_text = "kalender mati";
   else                      news_text = "aman" + (news_next_time > 0 ? ", berikutnya " + news_next_name + " @ " + TimeToString(news_next_time, TIME_MINUTES) : "");
   dashboard += ((is_trading_time && news_ok) ? "[OK]" : "[X]") + " Jam trading: "
                + (!InpUseSessionFilter ? "24 jam" : (is_trading_time ? "sesi aktif" : "di luar sesi [X]"))
                + " | Berita: " + news_text + "\n";

   // Spread
   dashboard += (InpMaxSpread > 0 ? (spread_ok ? "[OK]" : "[X]") : "[--]") + " Spread: " + DoubleToString(spread, _Digits)
                + (InpMaxSpread > 0 ? " (maks " + DoubleToString(InpMaxSpread, _Digits) + ")" : " (tidak dicek)")
                + " | Bid " + DoubleToString(bid, _Digits) + " Ask " + DoubleToString(ask, _Digits) + "\n";

   // [1] Efficiency Ratio: kecil = harga bolak-balik, besar = harga bergerak lurus
   dashboard += (filter_er_ok ? "[OK]" : "[X]") + " Gerak bolak-balik: ER " + DoubleToString(filter_er, 3) + " (maks " + DoubleToString(InpMaxER, 2) + ")"
                + " | dihitung " + TimeToString(filter_last_bar, TIME_MINUTES) + "\n";

   // [2] DI/ADX: selisih DI = seberapa condong ke satu arah, ADX naik = arah makin kuat
   dashboard += (filter_adx_ok ? "[OK]" : "[X]") + " Kekuatan arah: selisih DI " + DoubleToString(filter_di_spread, 1) + " (maks " + DoubleToString(InpMaxDISpread, 1) + ")"
                + " condong " + (filter_di_plus > filter_di_minus ? "NAIK" : "TURUN") + (di_ok ? "" : " [X]")
                + " | ADX " + DoubleToString(filter_adx, 1) + " " + (filter_adx_rising ? "naik 3 candle" : (filter_adx_falling ? "turun 3 candle" : "datar"))
                + (adx_brake ? " = arah menguat [X]" : "") + "\n";

   // [3] Kotak: harga tertinggi & terendah beberapa jam terakhir
   string box_name = "Kotak " + IntegerToString(InpBoxPeriod) + " candle " + StringSubstr(EnumToString(InpBoxTimeFrame), 7) + ": ";
   if(!InpUseBoxFilter)
      dashboard += "[--] " + box_name + "tidak dicek\n";
   else if(!box_ready)
      dashboard += "[X] " + box_name + "data belum siap\n";
   else
      dashboard += (box_hold ? "[X] " : "[OK] ") + box_name + DoubleToString(box_bottom, _Digits) + " - " + DoubleToString(box_top, _Digits)
                   + (box_hold ? " | tembus " + (string)(box_break_dir > 0 ? "ATAP" : "LANTAI") + " " + TimeToString(box_break_time, TIME_MINUTES) + ", tunggu s/d " + TimeToString(box_hold_until, TIME_MINUTES)
                               : " | harga masih di dalam") + "\n";

   // [4] Bollinger Band: pita lebar = ayunan harga besar
   if(!InpUseBBFilter)
      dashboard += "[--] Pita BB: tidak dicek\n";
   else if(!bb_ready)
      dashboard += "[X] Pita BB: data belum siap\n";
   else
      dashboard += (bb_ok ? "[OK]" : "[X]") + " Pita BB: lebar " + DoubleToString(bb_width, _Digits)
                   + (InpBBBaselinePeriod > 0 ? " = " + DoubleToString(bb_base_ratio, 2) + "x normal (maks " + DoubleToString(InpBBMaxBaselineRatio, 2) + "x)" + (bb_base_ok ? "" : " [X]") : "")
                   + " | " + DoubleToString(bb_width_ratio, 2) + "x rata-rata (maks " + DoubleToString(InpBBMaxWidthRatio, 2) + "x)" + (bb_open_ok ? "" : " [X]")
                   + (InpBBMaxWidth > 0 ? " | batas lebar " + DoubleToString(InpBBMaxWidth, _Digits) + (bb_abs_ok ? "" : " [X]") : "")
                   + (InpBBRequireInside ? " | harga " + (bb_inside ? "di dalam pita" : (bid > bb_upper ? "di atas pita [X]" : "di bawah pita [X]")) : "") + "\n";

   // MA: menentukan arah yang boleh dibuka
   string ma_name = "MA" + IntegerToString(InpMAPeriod) + " " + StringSubstr(EnumToString(InpMATimeFrame), 7) + ": ";
   if(!InpUseMAFilter)
      dashboard += "[--] MA: tidak dicek\n";
   else if(ma_value <= 0)
      dashboard += "[X] " + ma_name + "data belum siap\n";
   else if(ma_in_zone)
      dashboard += "[X] " + ma_name + DoubleToString(ma_value, _Digits) + ", harga terlalu dekat (dalam +/-" + DoubleToString(InpMAZoneDistance, _Digits) + ") -> Buy tidak, Sell tidak\n";
   else
      dashboard += ((ma_buy_ok || ma_sell_ok) ? "[OK] " : "[X] ") + ma_name + DoubleToString(ma_value, _Digits) + ", harga " + (bid > ma_value ? "DI ATAS" : "DI BAWAH")
                   + " -> Buy " + (ma_buy_ok ? "boleh" : "tidak") + ", Sell " + (ma_sell_ok ? "boleh" : "tidak") + "\n";
   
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
         if(guard_sell) LogOrderGuard("Auto Averaging Sell", guard_log_sell);
         else if(trade.Sell(new_lot, _Symbol, bid, 0, 0, "Auto Averaging Sell"))
           { guard_ms_sell = GetTickCount64(); guard_cnt_sell = sell_count; guard_log_sell = false; }
         else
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
         if(guard_buy) LogOrderGuard("Auto Averaging Buy", guard_log_buy);
         else if(trade.Buy(new_lot, _Symbol, ask, 0, 0, "Auto Averaging Buy"))
           { guard_ms_buy = GetTickCount64(); guard_cnt_buy = buy_count; guard_log_buy = false; }
         else
            Print("Gagal Averaging Buy: ", trade.ResultRetcode(), " - ", trade.ResultRetcodeDescription());
        }
      if(bid >= tp && tp > 0 && !closing_buy)
        {
         closing_buy = true; // kunci keputusan TP: terus ditutup walau harga bergerak
         CloseAll(POSITION_TYPE_BUY);
        }
     }
     
   Comment(dashboard);
  }

// --- FUNGSI JEDA ANTI ORDER GANDA ---
// true = order arah ini baru saja terkirim dan posisinya belum terlihat di daftar
// terminal (jumlah posisi masih sama seperti saat kirim) -> jangan kirim order lagi.
// Jeda lepas (sent_ms = 0) begitu jumlah posisi berubah atau waktu jeda habis.
bool OrderGuardActive(ulong &sent_ms, int count_at_send, int count_now)
  {
   if(sent_ms == 0) return false;
   if(InpOrderGuardSec <= 0 || count_now != count_at_send ||
      GetTickCount64() - sent_ms >= (ulong)InpOrderGuardSec * 1000)
     {
      sent_ms = 0;
      return false;
     }
   return true;
  }

// Dicetak sekali per jeda: bukti bahwa order ganda benar-benar tercegah
void LogOrderGuard(string order_name, bool &logged)
  {
   if(logged) return;
   logged = true;
   Print("Jeda anti order ganda: ", order_name, " ditahan, posisi dari order sebelumnya belum terlihat di daftar terminal");
  }

// --- FUNGSI FILTER SIDEWAYS (dihitung ulang hanya saat candle baru) ---
// Semua nilai memakai candle yang sudah tertutup (shift 1) agar stabil.
// Jika data belum siap, cache lama dipertahankan dan dicoba lagi tick berikutnya.
void UpdateSidewaysFilter()
  {
   datetime current_bar = iTime(_Symbol, InpFilterTimeFrame, 0);
   if(current_bar == 0 || current_bar == filter_last_bar) return;

   // 1. Kaufman Efficiency Ratio: jarak bersih / total jarak yang ditempuh
   double close[];
   ArraySetAsSeries(close, true);
   if(CopyClose(_Symbol, InpFilterTimeFrame, 1, InpERPeriod + 1, close) < InpERPeriod + 1) return;

   double net_move = MathAbs(close[0] - close[InpERPeriod]);
   double total_move = 0.0;
   for(int i = 0; i < InpERPeriod; i++)
      total_move += MathAbs(close[i] - close[i + 1]);

   // 2. ADX pada timeframe konteks (buffer 0 = ADX, 1 = +DI, 2 = -DI)
   //    ADX diambil 4 candle untuk mendeteksi arah (naik/turun 3 candle berturut)
   double adx[], di_plus[], di_minus[];
   ArraySetAsSeries(adx, true);
   if(CopyBuffer(adx_handle, 0, 1, 4, adx)      < 4  ||
      CopyBuffer(adx_handle, 1, 1, 1, di_plus)  <= 0 ||
      CopyBuffer(adx_handle, 2, 1, 1, di_minus) <= 0) return;

   // Semua data berhasil diambil: perbarui cache
   filter_er_net       = net_move;
   filter_er_total     = total_move;
   filter_er           = (total_move > 0) ? net_move / total_move : 0.0;
   filter_adx          = adx[0];
   filter_di_plus      = di_plus[0];
   filter_di_minus     = di_minus[0];
   filter_di_spread    = MathAbs(di_plus[0] - di_minus[0]);
   filter_adx_rising   = (adx[0] > adx[1] && adx[1] > adx[2] && adx[2] > adx[3]);
   filter_adx_falling  = (adx[0] < adx[1] && adx[1] < adx[2] && adx[2] < adx[3]);

   filter_er_ok  = (filter_er < InpMaxER);

   // Kondisi utama: DI spread kecil (responsif, smoothing tunggal).
   // Rem tambahan: ADX sedang membangun tren (naik 3 candle berturut di atas floor) -> tolak.
   bool adx_building_trend = (filter_adx_rising && filter_adx > InpADXRiseFloor);
   filter_adx_ok = (filter_di_spread < InpMaxDISpread) && !adx_building_trend;

   filter_last_bar = current_bar;
  }

// --- FUNGSI FILTER BOLLINGER BAND (dihitung ulang hanya saat candle baru) ---
// Buffer iBands: 0 = garis tengah, 1 = pita atas, 2 = pita bawah.
// Tiga syarat lebar pita (candle tertutup terakhir), semua harus lolos:
// 1. "buka"  : lebar / rata-rata lebar InpBBWidthAvgPeriod candle SEBELUMNYA
//              <= InpBBMaxWidthRatio -> pita tidak sedang membuka.
// 2. "normal": lebar / MEDIAN lebar InpBBBaselinePeriod candle sebelumnya
//              <= InpBBMaxBaselineRatio -> pita tidak lebar dibanding keadaan
//              normal beberapa hari terakhir. Syarat 1 saja tidak cukup: sesudah
//              beberapa jam volatile, pita lebar sudah dianggap "rata-rata".
// 3. "maks"  : lebar <= InpBBMaxWidth (satuan harga), jika diisi.
// Candle terakhir tidak ikut dirata-rata supaya pelebaran mendadak tidak tersamarkan.
// Jika data belum siap, cache lama dipertahankan dan dicoba lagi tick berikutnya.
void UpdateBBFilter()
  {
   if(!InpUseBBFilter) return;

   datetime current_bar = iTime(_Symbol, InpBBTimeFrame, 0);
   if(current_bar == 0 || current_bar == bb_last_bar) return;

   int need = MathMax(InpBBWidthAvgPeriod, InpBBBaselinePeriod) + 1;
   double upper[], lower[];
   ArraySetAsSeries(upper, true); ArraySetAsSeries(lower, true);
   // Indeks 0 = candle tertutup terakhir (shift 1)
   if(CopyBuffer(bb_handle, 1, 1, need, upper) < need ||
      CopyBuffer(bb_handle, 2, 1, need, lower) < need) return;

   double sum = 0.0;
   double base[];
   if(InpBBBaselinePeriod > 0) ArrayResize(base, InpBBBaselinePeriod);
   for(int k = 0; k < need; k++)
     {
      // Histori belum cukup untuk menghitung pita pada candle ini
      if(upper[k] == EMPTY_VALUE || lower[k] == EMPTY_VALUE || upper[k] <= 0 || lower[k] <= 0) return;
      if(k >= 1 && k <= InpBBWidthAvgPeriod) sum += upper[k] - lower[k];
      if(k >= 1 && k <= InpBBBaselinePeriod) base[k - 1] = upper[k] - lower[k];
     }

   // Median lebar = lebar "normal"; tidak terseret oleh lonjakan sesaat
   double median = 0.0;
   if(InpBBBaselinePeriod > 0)
     {
      ArraySort(base);
      int mid = InpBBBaselinePeriod / 2;
      median = (InpBBBaselinePeriod % 2 == 1) ? base[mid] : (base[mid - 1] + base[mid]) / 2.0;
     }

   bb_upper       = upper[0];
   bb_lower       = lower[0];
   bb_width       = upper[0] - lower[0];
   bb_width_avg   = sum / InpBBWidthAvgPeriod;
   bb_width_ratio = (bb_width_avg > 0) ? bb_width / bb_width_avg : 0.0;
   bb_width_base  = median;
   bb_base_ratio  = (median > 0) ? bb_width / median : 0.0;
   bb_open_ok     = (bb_width_ratio <= InpBBMaxWidthRatio);
   bb_base_ok     = (InpBBBaselinePeriod <= 0 || bb_base_ratio <= InpBBMaxBaselineRatio);
   bb_abs_ok      = (InpBBMaxWidth <= 0 || bb_width <= InpBBMaxWidth);
   bb_width_ok    = (bb_open_ok && bb_base_ok && bb_abs_ok);
   bb_ready       = true;
   bb_last_bar    = current_bar;
  }

// --- FUNGSI FILTER BREAKOUT KOTAK ---
// Kotak = high tertinggi & low terendah InpBoxPeriod candle TERTUTUP (candle berjalan
// tidak ikut, supaya harga bisa "keluar"). Dihitung ulang tiap candle baru, breakout
// dicek tiap tick. Breakout menahan entry awal sampai akhir candle breakout +
// InpBoxCooldownBars candle. Jika data belum siap, kotak lama dipertahankan.
void UpdateBoxFilter(double bid)
  {
   if(!InpUseBoxFilter) return;

   int psec = PeriodSeconds(InpBoxTimeFrame);
   datetime current_bar = iTime(_Symbol, InpBoxTimeFrame, 0);
   if(current_bar == 0) return;

   if(current_bar != box_last_bar)
     {
      // Saat pertama jalan, candle tertutup terakhir ikut diperiksa (scan) supaya
      // masa tahan dari breakout sebelum EA dipasang/restart tidak hilang.
      int scan = (box_last_bar == 0) ? InpBoxCooldownBars : 0;
      int need = InpBoxPeriod + scan;

      double high[], low[], atr[];
      datetime tm[];
      ArraySetAsSeries(high, true); ArraySetAsSeries(low, true);
      ArraySetAsSeries(atr, true);  ArraySetAsSeries(tm, true);
      // Indeks k pada array = candle shift k+1 (0 = candle tertutup terakhir)
      if(CopyHigh(_Symbol, InpBoxTimeFrame, 1, need, high) < need ||
         CopyLow(_Symbol, InpBoxTimeFrame, 1, need, low)   < need ||
         CopyTime(_Symbol, InpBoxTimeFrame, 1, need, tm)   < need ||
         CopyBuffer(atr_handle, 0, 1, scan + 1, atr)       < scan + 1) return;

      // Dari candle terlama ke terbaru, sehingga breakout terbaru yang dipakai
      for(int j = scan - 1; j >= 0; j--)
        {
         double top = high[j + 1], bottom = low[j + 1];
         for(int k = j + 2; k <= j + InpBoxPeriod; k++)
           {
            if(high[k] > top)    top = high[k];
            if(low[k]  < bottom) bottom = low[k];
           }
         double buf = InpBoxBufferATR * atr[j + 1];
         int dir = (high[j] > top + buf) ? 1 : ((low[j] < bottom - buf) ? -1 : 0);
         if(dir != 0)
           {
            box_break_dir  = dir;
            box_break_time = tm[j];
            box_hold_until = tm[j] + (datetime)((1 + InpBoxCooldownBars) * psec);
           }
        }

      double top = high[0], bottom = low[0];
      for(int k = 1; k < InpBoxPeriod; k++)
        {
         if(high[k] > top)    top = high[k];
         if(low[k]  < bottom) bottom = low[k];
        }

      box_top        = top;
      box_bottom     = bottom;
      box_buffer     = InpBoxBufferATR * atr[0];
      box_time_start = tm[InpBoxPeriod - 1];
      box_last_bar   = current_bar;
      box_ready      = true;
      box_redraw     = true;
     }

   if(!box_ready || bid <= 0) return;

   // Cek breakout tiap tick terhadap kotak + jarak pengaman
   int dir = (bid > box_top + box_buffer) ? 1 : ((bid < box_bottom - box_buffer) ? -1 : 0);
   if(dir == 0) return;

   box_hold_until = box_last_bar + (datetime)((1 + InpBoxCooldownBars) * psec);

   // Catat & tandai sekali per candle (atau saat arah berganti)
   if(box_mark_bar != box_last_bar || dir != box_break_dir)
     {
      box_break_dir  = dir;
      box_break_time = TimeCurrent();
      box_mark_bar   = box_last_bar;
      Print("Breakout kotak ", (dir > 0 ? "ATAP " : "LANTAI "), DoubleToString(dir > 0 ? box_top : box_bottom, _Digits),
            " (bid ", DoubleToString(bid, _Digits), "): entry awal ditahan s/d ", TimeToString(box_hold_until, TIME_DATE|TIME_MINUTES));

      if(box_can_draw)
        {
         string name = BOX_PREFIX + "BRK_" + IntegerToString((long)box_last_bar) + (dir > 0 ? "_U" : "_D");
         if(ObjectFind(0, name) < 0 && ObjectCreate(0, name, OBJ_ARROW, 0, TimeCurrent(), bid))
           {
            ObjectSetInteger(0, name, OBJPROP_ARROWCODE, dir > 0 ? 233 : 234);
            ObjectSetInteger(0, name, OBJPROP_ANCHOR, dir > 0 ? ANCHOR_TOP : ANCHOR_BOTTOM);
            ObjectSetInteger(0, name, OBJPROP_COLOR, InpBoxColorHold);
            ObjectSetInteger(0, name, OBJPROP_WIDTH, 2);
            ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
            ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
            ObjectSetString(0, name, OBJPROP_TOOLTIP, "Breakout kotak " + (dir > 0 ? "atap" : "lantai"));
           }
        }
      box_redraw = true;
     }
  }

// --- FUNGSI GAMBAR KOTAK DI CHART ---
// Persegi = kotak (atap/lantai), garis putus-putus = batas pemicu (kotak +/- jarak).
// Hanya digambar ulang saat kotak berubah atau status tahan berganti.
void DrawBox(bool in_hold)
  {
   if(!box_can_draw || !box_ready) return;
   if(!box_redraw && in_hold == box_drawn_hold) return;

   color clr = in_hold ? InpBoxColorHold : InpBoxColor;
   datetime t1 = box_time_start;
   datetime t2 = box_last_bar + (datetime)PeriodSeconds(InpBoxTimeFrame);

   SetBoxObject(BOX_PREFIX + "RECT", OBJ_RECTANGLE, t1, box_top, t2, box_bottom, clr, STYLE_SOLID, 2);
   if(box_buffer > 0)
     {
      SetBoxObject(BOX_PREFIX + "TRIG_UP", OBJ_TREND, t1, box_top + box_buffer,    t2, box_top + box_buffer,    clr, STYLE_DOT, 1);
      SetBoxObject(BOX_PREFIX + "TRIG_DN", OBJ_TREND, t1, box_bottom - box_buffer, t2, box_bottom - box_buffer, clr, STYLE_DOT, 1);
     }
   else
     {
      ObjectDelete(0, BOX_PREFIX + "TRIG_UP");
      ObjectDelete(0, BOX_PREFIX + "TRIG_DN");
     }

   box_redraw = false;
   box_drawn_hold = in_hold;
   ChartRedraw(0);
  }

void SetBoxObject(string name, ENUM_OBJECT type, datetime t1, double p1, datetime t2, double p2, color clr, ENUM_LINE_STYLE style, int width)
  {
   if(ObjectFind(0, name) < 0)
     {
      if(!ObjectCreate(0, name, type, 0, t1, p1, t2, p2)) return;
      ObjectSetInteger(0, name, OBJPROP_FILL, false);
      ObjectSetInteger(0, name, OBJPROP_BACK, true);
      ObjectSetInteger(0, name, OBJPROP_RAY_RIGHT, false);
      ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
      ObjectSetInteger(0, name, OBJPROP_STYLE, style);
      ObjectSetInteger(0, name, OBJPROP_WIDTH, width);
     }
   ObjectMove(0, name, 0, t1, p1);
   ObjectMove(0, name, 1, t2, p2);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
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
