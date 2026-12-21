//+------------------------------------------------------------------+
//|                                  Auto_Martingale_Grid_BB_Mod.mq5 |
//|   Versi 4.36 (Sideways + BB Zone + News + Weekend + TP broker)   |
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
//|      - market sideways (3 filter di langkah 2 lolos semua)       |
//|      - spread (ask - bid) <= InpMaxSpread (0 = tidak dicek)      |
//|      - tidak dalam jendela berita (lihat FILTER NEWS di bawah)   |
//|      - tidak dalam blackout manual (lihat di bawah)              |
//|      - bid di dalam zona entry BB (lihat di bawah)               |
//|      - guard intra-candle OK (lihat di bawah)                    |
//|      - bukan Jumat malam / akhir pekan (lihat di bawah)          |
//|      - tidak sedang menutup basket Sell (lihat langkah 5)        |
//|    Buka Buy dgn InpInitialLot jika SEMUA terpenuhi:              |
//|      - belum ada posisi Buy                                      |
//|      - dalam sesi trading                                        |
//|      - market sideways (3 filter di langkah 2 lolos semua)       |
//|      - spread <= InpMaxSpread                                    |
//|      - tidak dalam jendela berita                                |
//|      - tidak dalam blackout manual                               |
//|      - ask di dalam zona entry BB (lihat di bawah)               |
//|      - guard intra-candle OK (lihat di bawah)                    |
//|      - bukan Jumat malam / akhir pekan (lihat di bawah)          |
//|      - tidak sedang menutup basket Buy (lihat langkah 5)         |
//|    Buy dan Sell BISA terbuka bersamaan (hedging dua arah).       |
//|                                                                  |
//|    FILTER NEWS (InpUseNewsFilter): kalender ekonomi MT5.         |
//|    Berita mata uang InpNewsCurrencies berdampak HIGH (atau       |
//|    HIGH+MODERATE jika InpNewsHighOnly = false). Entry ditahan    |
//|    dari InpNewsMinutesBefore sebelum sampai InpNewsMinutesAfter  |
//|    sesudah waktu berita. Dicek ulang tiap 60 detik.              |
//|    TIDAK tersedia di strategy tester (di sana tidak menahan).    |
//|    Jika kalender GAGAL dibaca saat live dan InpNewsBlockOnFail   |
//|    = true, entry awal ditahan sampai kalender terbaca lagi.      |
//|                                                                  |
//|    BLACKOUT MANUAL InpBlackout1..3 ("HH:MM-HH:MM", WIB):         |
//|    jendela larangan tetap, berlaku juga di tester dan TIDAK      |
//|    bergantung pada InpUseNewsFilter. Kosongkan untuk mematikan.  |
//|    Nilai bawaan: lihat input (sore-malam = data & sesi US,       |
//|    dini hari-pagi = rollover/swap & pasar tipis).                |
//|                                                                  |
//|    ZONA ENTRY BB: harga harus berjarak minimal InpBBZonePct      |
//|    (% dari lebar band) dari upper DAN lower band, yaitu:         |
//|      lower + zona  <=  harga  <=  upper - zona                   |
//|    Tujuannya mencegah Buy tepat di resistance / Sell tepat di    |
//|    support, dan mencegah re-entry langsung di titik TP grid      |
//|    sebelumnya (yang biasanya berada di tepi band).               |
//|    Band yang dipakai = cache filter (candle tertutup).           |
//|    InpBBZonePct = 0 menonaktifkan zona.                          |
//|                                                                  |
//|    GUARD INTRA-CANDLE (InpUseIntraGuard, dicek TIAP TICK):       |
//|    Filter sideways hanya menilai candle tertutup, jadi breakout  |
//|    di tengah candle berjalan tidak terlihat s.d. 15 menit.       |
//|    Guard ini menutup celah itu: jika range (high-low) candle     |
//|    filter yang sedang berjalan > InpMaxIntraRangePct % dari      |
//|    lebar BB cache, entry awal ditahan sampai candle selesai      |
//|    dan filter menilai ulang. Averaging tidak terpengaruh.        |
//|                                                                  |
//|    FILTER AKHIR PEKAN (InpUseWeekendFilter):                     |
//|    Tidak ada entry awal dari Jumat InpFridayStopWIB s.d. market  |
//|    tutup (Sabtu pagi WIB), untuk menghindari gap pembukaan Senin.|
//|    Jam awal pembukaan Senin ditahan blackout dini hari-pagi.     |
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
//|    Order yang gagal (mis. margin tidak cukup) TIDAK diulang tiap |
//|    tick: arah itu menunggu InpRetryDelaySec detik lalu mencoba   |
//|    lagi dengan lot yang sama. Berlaku juga untuk entry awal.     |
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
//|    TP DI BROKER (InpUseBrokerTP = true, rancangan gabungan):     |
//|    Harga TP basket yang sama ditulis ke kolom TP SETIAP posisi   |
//|    di broker, sehingga basket tetap tertutup walau EA mati.      |
//|    - Order entry/averaging dikirim langsung dengan TP perkiraan. |
//|    - Tiap tick EA mencocokkan TP semua posisi dengan target;     |
//|      yang berbeda diubah (async, dengan jeda bila gagal).        |
//|    - EA tetap jadi cadangan: jika harga menyentuh target, atau   |
//|      broker menutup SATU posisi lewat TP, seluruh basket arah    |
//|      itu ditutup (mencegah basket tertutup sebagian).            |
//|    - SL posisi tidak diubah. Posisi manual (magic 0) ikut diberi |
//|      TP karena termasuk basket.                                  |
//|                                                                  |
//| 6. DASHBOARD                                                     |
//|    Tabel di chart (label huruf Consolas): entry awal + penyebab, |
//|    kolom SYARAT | STATUS [OK]/[X]/[--] | KETERANGAN, lalu:       |
//|    status news (berita aktif / berikutnya / blackout), nilai &   |
//|    status 3 filter sideways, status guard intra-candle, status   |
//|    akhir pekan, batas                                            |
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
//| - Input diperiksa saat start: angka di luar batas atau jam yang  |
//|   bukan HH:MM membuat EA menolak jalan (pesan di tab Experts).   |
//+------------------------------------------------------------------+
#property copyright "Strategi Trading"
#property link      "https://www.mql5.com"
#property version   "4.36"

#include <Trade\Trade.mqh>

//--- Input Parameters --- 
input group "=== SETTING LOT & GRID ==="
input double   InpInitialLot         = 0.02;
input double   InpGridDistance       = 2.5;     // Jarak Averaging
input int      InpMaxPositions       = 25;      // Maksimal Posisi Averaging
input double   InpTakeProfitSingle   = 1.0;
input double   InpTakeProfitBEP      = 1.0;     // TP BEP
input double   InpLotMultiplier      = 1.2;
input ulong    InpMagicNumber        = 88888;
input int      InpRetryDelaySec      = 10;      // Jeda coba lagi setelah order gagal (detik)
input bool     InpUseBrokerTP        = true;    // Pasang TP basket di broker (EA tetap cadangan)

input group "=== FILTER SIDEWAYS (dihitung per candle baru) ==="
input ENUM_TIMEFRAMES InpFilterTimeFrame = PERIOD_M15; // Timeframe BB & ER
input int      InpBBPeriod           = 10;         // Periode BB
input double   InpBBDeviation        = 2.0;        // Deviasi BB
input double   InpMaxBBWidthPct      = 1.0;        // Maks lebar BB (% harga)
input int      InpERPeriod           = 10;         // Periode ER
input double   InpMaxER              = 0.4;        // Maks ER (0=sideways, 1=tren)
input ENUM_TIMEFRAMES InpADXTimeFrame = PERIOD_M15; // Timeframe ADX/DI
input int      InpADXPeriod          = 20;         // Periode ADX/DI
input double   InpMaxDISpread        = 8.0;        // Maks |+DI - -DI|
input double   InpADXRiseFloor       = 15.0;       // Tolak jika ADX naik 3 candle & di atas nilai ini

input group "=== GUARD INTRA-CANDLE (dicek tiap tick) ==="
input bool     InpUseIntraGuard      = true;       // Tahan entry saat candle berjalan bergerak besar
input double   InpMaxIntraRangePct   = 60.0;       // Maks range candle berjalan (% lebar BB)

input group "=== FILTER AKHIR PEKAN ==="
input bool     InpUseWeekendFilter   = true;       // Tanpa entry awal Jumat malam
input string   InpFridayStopWIB      = "18:00";    // Jam stop entry hari Jumat (WIB)

input group "=== ZONA ENTRY BOLLINGER BANDS ==="
input double   InpBBZonePct          = 10.0;       // Jarak min dari tepi BB (% lebar), 0=off

input group "=== AKTIVASI SESI TRADING ==="
input bool     InpUseSessionFilter   = true;     // false: entry 24 jam
input bool     InpUseAsia            = true;
input bool     InpUseEropa           = false;     
input bool     InpUseUS              = false;     
// Jam sesi WIB, jadwal musim dingin. Musim panas: Eropa & US maju 1 jam.
input string   InpAsiaStart          = "07:00";   // Tokyo buka 09:00 JST  
input string   InpAsiaEnd            = "16:00";   // Tokyo tutup 18:00 JST  
input string   InpEropaStart         = "15:00";   // London buka 08:00 GMT  
input string   InpEropaEnd           = "00:00";   // London tutup 17:00 GMT  
input string   InpUSStart            = "20:00";   // New York buka 08:00 EST
input string   InpUSEnd              = "05:00";   // New York tutup 17:00 EST

input group "=== FILTER SPREAD ==="
input double   InpMaxSpread          = 0.4;      // Maks spread entry awal (harga), 0=off

input group "=== FILTER NEWS (Kalender Ekonomi MT5) ==="
input bool     InpUseNewsFilter      = true;     // Aktifkan filter berita
input string   InpNewsCurrencies     = "USD";    // Mata uang dipantau, pisah koma
input bool     InpNewsHighOnly       = true;     // false: dampak tinggi + sedang
input int      InpNewsMinutesBefore  = 180;      // Menit sebelum berita
input int      InpNewsMinutesAfter   = 60;       // Menit sesudah berita
input bool     InpNewsBlockOnFail    = true;     // Tahan entry jika kalender gagal dibaca

input group "=== BLACKOUT MANUAL (tidak bergantung filter news) ==="
input string   InpBlackout1          = "17:00-22:15"; // Blackout WIB "HH:MM-HH:MM"
input string   InpBlackout2          = "02:00-09:00"; // Blackout WIB
input string   InpBlackout3          = "";       // Blackout WIB (kosong = off)

input group "=== TAMPILAN DASHBOARD ==="
input int      InpDashFontSize       = 9;            // Ukuran huruf dashboard
input color    InpDashAlertColor     = clrOrangeRed; // Warna baris berstatus [X]
input color    InpDashBgColor        = clrNONE;      // Warna latar tabel (None = ikut latar chart)

CTrade trade;

int AsiaStartMin, AsiaEndMin, EropaStartMin, EropaEndMin, USStartMin, USEndMin;
int bb_handle, adx_handle;
int friday_stop_min = 0;               // InpFridayStopWIB dalam menit

// Jendela blackout manual (menit WIB), -1 = tidak dipakai
int blackout_start[3] = {-1, -1, -1}, blackout_end[3] = {-1, -1, -1};

// Cache filter news, diperbarui tiap 60 detik
datetime news_last_check = 0;
bool     news_active = false;          // sedang dalam jendela before/after sebuah berita
bool     news_calendar_ok = false;     // kalender berhasil diakses (false di tester / offline)
bool     news_calendar_fail = false;   // live: kalender dicoba dibaca tetapi gagal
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

// Status penutupan basket: TP sudah tersentuh tapi belum semua posisi tertutup.
// Selama flag aktif, EA terus mencoba menutup tiap tick (apa pun harganya)
// sampai arah tersebut kosong, dan entry/averaging arah itu ditahan.
bool closing_buy = false, closing_sell = false;

// Jeda setelah order gagal: arah itu baru boleh mengirim order lagi setelah waktu ini.
datetime retry_buy_after = 0, retry_sell_after = 0;

// TP di broker: setelah mengirim perubahan TP, tunggu sebentar sebelum mengirim
// lagi (memberi waktu server memproses; setelah gagal menunggu InpRetryDelaySec).
#define TP_SYNC_WAIT_SEC 2

// Dashboard: nama awal label di chart dan huruf sama-lebar yang dipakai
#define DASH_PREFIX "AVGM_DASH_"
#define DASH_FONT   "Consolas"
// Setelan "Chart on foreground" milik chart sebelum EA dipasang (-1 = belum disimpan).
// EA mematikannya agar tabel tergambar DI ATAS candle, dan mengembalikannya saat dilepas.
long chart_fg_saved = -1;
datetime tp_sync_buy_after = 0, tp_sync_sell_after = 0;

// --- FUNGSI INISIALISASI UTAMA ---
int OnInit()
  {
   trade.SetExpertMagicNumber(InpMagicNumber);
   trade.SetDeviationInPoints(50);
   Comment("");   // hapus tulisan Comment() versi lama; dashboard kini berupa label

   // Tabel harus tergambar di atas candle: matikan "Chart on foreground"
   chart_fg_saved = ChartGetInteger(0, CHART_FOREGROUND);
   ChartSetInteger(0, CHART_FOREGROUND, false);
   
   // Validasi input angka: nilai di luar batas membuat EA menolak jalan
   if(InpInitialLot <= 0)                                  return InputError("InpInitialLot harus > 0");
   if(InpGridDistance <= 0)                                return InputError("InpGridDistance harus > 0");
   if(InpMaxPositions < 1)                                 return InputError("InpMaxPositions harus >= 1");
   if(InpTakeProfitSingle < 0 || InpTakeProfitBEP < 0)     return InputError("InpTakeProfitSingle / InpTakeProfitBEP tidak boleh negatif");
   if(InpLotMultiplier <= 0)                               return InputError("InpLotMultiplier harus > 0");
   if(InpRetryDelaySec < 0)                                return InputError("InpRetryDelaySec tidak boleh negatif");
   if(InpDashFontSize < 6 || InpDashFontSize > 30)         return InputError("InpDashFontSize harus 6 s.d. 30");
   if(InpBBPeriod < 2 || InpBBDeviation <= 0)              return InputError("InpBBPeriod harus >= 2 dan InpBBDeviation > 0");
   if(InpERPeriod < 1 || InpADXPeriod < 1)                 return InputError("InpERPeriod dan InpADXPeriod harus >= 1");
   if(InpUseIntraGuard && InpMaxIntraRangePct <= 0)        return InputError("InpMaxIntraRangePct harus > 0");
   if(InpBBZonePct < 0 || InpBBZonePct >= 50)              return InputError("InpBBZonePct harus 0 s.d. kurang dari 50");
   if(InpNewsMinutesBefore < 0 || InpNewsMinutesAfter < 0) return InputError("InpNewsMinutesBefore / InpNewsMinutesAfter tidak boleh negatif");

   // Validasi & konversi jam: harus "HH:MM" (00:00 s.d. 23:59)
   if(!ReadTime("InpAsiaStart", InpAsiaStart, AsiaStartMin)   || !ReadTime("InpAsiaEnd", InpAsiaEnd, AsiaEndMin)    ||
      !ReadTime("InpEropaStart", InpEropaStart, EropaStartMin) || !ReadTime("InpEropaEnd", InpEropaEnd, EropaEndMin) ||
      !ReadTime("InpUSStart", InpUSStart, USStartMin)         || !ReadTime("InpUSEnd", InpUSEnd, USEndMin)          ||
      !ReadTime("InpFridayStopWIB", InpFridayStopWIB, friday_stop_min))
      return(INIT_PARAMETERS_INCORRECT);

   if(!ParseBlackout(InpBlackout1, 0)) return InputError("InpBlackout1 = \"" + InpBlackout1 + "\" harus \"HH:MM-HH:MM\" atau kosong");
   if(!ParseBlackout(InpBlackout2, 1)) return InputError("InpBlackout2 = \"" + InpBlackout2 + "\" harus \"HH:MM-HH:MM\" atau kosong");
   if(!ParseBlackout(InpBlackout3, 2)) return InputError("InpBlackout3 = \"" + InpBlackout3 + "\" harus \"HH:MM-HH:MM\" atau kosong");

   // Inisialisasi Indikator Filter
   bb_handle = iBands(_Symbol, InpFilterTimeFrame, InpBBPeriod, 0, InpBBDeviation, PRICE_CLOSE);
   if(bb_handle == INVALID_HANDLE) { Print("Gagal memuat indikator BB"); return(INIT_FAILED); }

   adx_handle = iADX(_Symbol, InpADXTimeFrame, InpADXPeriod);
   if(adx_handle == INVALID_HANDLE) { Print("Gagal memuat indikator ADX"); return(INIT_FAILED); }

   return(INIT_SUCCEEDED);
  }

// --- FUNGSI DEINISIALISASI: bersihkan dashboard dari chart ---
void OnDeinit(const int reason)
  {
   ObjectsDeleteAll(0, DASH_PREFIX);
   Comment("");
   if(chart_fg_saved >= 0) ChartSetInteger(0, CHART_FOREGROUND, chart_fg_saved);
   ChartRedraw(0);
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

   // Filter spread & news (hanya untuk entry awal)
   double spread = ask - bid;
   bool spread_ok = (InpMaxSpread <= 0 || spread <= InpMaxSpread);

   UpdateNewsFilter();
   bool in_blackout = IsManualBlackout();
   // Kalender gagal dibaca saat live -> entry ditahan (jika InpNewsBlockOnFail).
   // Blackout manual berdiri sendiri: tetap berlaku walau InpUseNewsFilter = false.
   bool cal_block   = InpNewsBlockOnFail && news_calendar_fail;
   bool news_ok     = !InpUseNewsFilter || (!news_active && !cal_block);
   bool blackout_ok = !in_blackout;

   // Guard intra-candle (dicek tiap tick): filter sideways hanya menilai candle
   // yang sudah tertutup, sehingga breakout di tengah candle berjalan tidak
   // terlihat sampai 15 menit kemudian. Guard ini menutup celah itu: jika range
   // candle filter yang SEDANG berjalan sudah melebihi X% lebar BB, market
   // sedang bergerak cepat -> entry awal ditahan sampai candle selesai dan
   // filter menilai ulang. Averaging tidak terpengaruh.
   double intra_range = iHigh(_Symbol, InpFilterTimeFrame, 0) - iLow(_Symbol, InpFilterTimeFrame, 0);
   double intra_max   = bb_width * InpMaxIntraRangePct / 100.0;
   bool   intra_ok    = !InpUseIntraGuard || !zone_ready || (intra_range <= intra_max);

   // Filter akhir pekan: tanpa entry awal Jumat malam s.d. market tutup. Averaging tidak terpengaruh.
   bool weekend_ok = !InpUseWeekendFilter || !IsWeekendBlock();

   bool entry_allowed = is_trading_time && is_sideways && spread_ok && news_ok && blackout_ok && intra_ok && weekend_ok;

   if(sell_count == 0 && !closing_sell && entry_allowed && sell_zone_ok)
      SendOrder(ORDER_TYPE_SELL, CalculateLot(InpInitialLot), bid, bid - InpTakeProfitSingle, "First Auto Sell", retry_sell_after);

   if(buy_count == 0 && !closing_buy && entry_allowed && buy_zone_ok)
      SendOrder(ORDER_TYPE_BUY, CalculateLot(InpInitialLot), ask, ask + InpTakeProfitSingle, "First Auto Buy", retry_buy_after);

   // --- DASHBOARD LAYAR (tabel) ---
   // Digambar sebagai label berhuruf Consolas (semua huruf sama lebar) supaya
   // kolom rata seperti tabel; Comment() memakai huruf proporsional sehingga
   // kolomnya tidak bisa rata. Lebar tiap baris dijaga <= 63 huruf.
   // Kolom: SYARAT (14) | STATUS (6) | KETERANGAN (42, dilipat jika panjang).
   // Status: [OK] lolos, [X] menahan entry awal, [--] tidak dipakai / off.
   string tf_filter = StringSubstr(EnumToString(InpFilterTimeFrame), 7);   // "PERIOD_M15" -> "M15"
   string tf_adx    = StringSubstr(EnumToString(InpADXTimeFrame), 7);
   int    wib_min   = CurrentMinuteWIB();
   string dash_sep  = "--------------------------------------------------------------\n";

   string dashboard = "EA AVG MARTINGALE v4.36 | server " + TimeToString(TimeCurrent(), TIME_DATE|TIME_MINUTES) +
                      " | WIB " + StringFormat("%02d:%02d", wib_min / 60, wib_min % 60) + "\n";

   // Kesimpulan entry awal + penyebab jika ditahan
   string why = "";
   if(!is_trading_time)                why += ", di luar sesi";
   if(!is_sideways)                    why += ", pasar tidak sideways";
   if(!spread_ok)                      why += ", spread lebar";
   if(InpUseNewsFilter && news_active) why += ", ada berita";
   if(InpUseNewsFilter && cal_block)   why += ", kalender gagal dibaca";
   if(in_blackout)                     why += ", blackout";
   if(!intra_ok)                       why += ", candle bergerak besar";
   if(!weekend_ok)                     why += ", akhir pekan";

   dashboard += dash_sep;
   dashboard += Row("SYARAT", "STATUS", "KETERANGAN");
   dashboard += dash_sep;
   dashboard += Row("ENTRY AWAL", Mark(why == ""), why == "" ? "boleh" : "ditahan: " + StringSubstr(why, 2));
   dashboard += dash_sep;

   dashboard += Row("Sesi", InpUseSessionFilter ? Mark(is_trading_time) : "[--]",
                    InpUseSessionFilter ? (is_trading_time ? "aktif" : "di luar sesi") : "off (entry 24 jam)");

   dashboard += Row("Spread", InpMaxSpread > 0 ? Mark(spread_ok) : "[--]",
                    DoubleToString(spread, _Digits) + (InpMaxSpread > 0 ? " (maks " + DoubleToString(InpMaxSpread, _Digits) + ")" : " (tidak dibatasi)"));

   // Berita (jam berita = jam server)
   string news_st = "[OK]", news_val = "";
   if(!InpUseNewsFilter)       { news_st = "[--]"; news_val = "off"; }
   else if(news_active)        { news_st = "[X]";  news_val = news_active_name + " @ " + TimeToString(news_active_time, TIME_MINUTES) + " server"; }
   else if(cal_block)          { news_st = "[X]";  news_val = "kalender gagal dibaca"; }
   else if(!news_calendar_ok)  { news_st = "[--]"; news_val = "kalender tidak tersedia"; }
   else if(news_next_time > 0) news_val = "berikutnya " + news_next_name + " @ " + TimeToString(news_next_time, TIME_MINUTES) + " server";
   dashboard += Row("Berita", news_st, news_val);

   dashboard += Row("Blackout", Mark(!in_blackout), in_blackout ? "aktif" : "");

   // Tiga filter sideways (dinilai pada candle tertutup terakhir)
   dashboard += Row("Lebar BB " + tf_filter, Mark(filter_bb_ok),
                    DoubleToString(filter_bb_width_pct, 3) + "% (maks " + DoubleToString(InpMaxBBWidthPct, 2) + "%)");
   dashboard += Row("ER " + tf_filter, Mark(filter_er_ok),
                    DoubleToString(filter_er, 3) + " (maks " + DoubleToString(InpMaxER, 2) + ")");
   dashboard += Row("DI/ADX " + tf_adx, Mark(filter_adx_ok),
                    "selisih DI " + DoubleToString(filter_di_spread, 1) + " (maks " + DoubleToString(InpMaxDISpread, 1) + ") " + (filter_di_plus > filter_di_minus ? "naik" : "turun") +
                    ", ADX " + DoubleToString(filter_adx, 1) + " " + (filter_adx_rising ? "naik 3x" : (filter_adx_falling ? "turun 3x" : "datar")));

   dashboard += Row("Guard candle", InpUseIntraGuard ? Mark(intra_ok) : "[--]",
                    InpUseIntraGuard ? "range " + DoubleToString(intra_range, _Digits) + " (maks " + DoubleToString(intra_max, _Digits) + ")" : "off");

   dashboard += Row("Akhir pekan", InpUseWeekendFilter ? Mark(weekend_ok) : "[--]",
                    InpUseWeekendFilter ? (weekend_ok ? "" : "entry ditahan") : "off");

   dashboard += Row("Zona BB Sell", zone_ready ? Mark(sell_zone_ok) : "[--]",
                    zone_ready ? DoubleToString(zone_lower, _Digits) + " - " + DoubleToString(zone_upper, _Digits) : "data belum siap");
   dashboard += Row("Zona BB Buy", zone_ready ? Mark(buy_zone_ok) : "[--]",
                    zone_ready ? "harga di " + DoubleToString((bid - filter_bb_lower) / bb_width * 100.0, 0) + "% lebar pita" : "");

   // Tabel posisi: satu baris per arah
   dashboard += dash_sep;
   dashboard += PosRow("ARAH", "POS", "LOT", "FLOAT $", "TAMBAH", "BEP", "TP", "TP BRK");
   dashboard += dash_sep;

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
      bool   avg_sent = false;

      // Buka Posisi Martingale Baru
      if(sell_count < InpMaxPositions && !closing_sell && last_sell_price > 0 && bid >= next_sell_price)
        {
         double new_lot = CalculateLot(initial_sell_lot * MathPow(InpLotMultiplier, sell_count));
         // TP perkiraan untuk posisi baru = target basket setelah posisi ini masuk
         double new_bep = (sum_sell_value + bid * new_lot) / (sum_sell_volume + new_lot);
         avg_sent = SendOrder(ORDER_TYPE_SELL, new_lot, bid, new_bep - InpTakeProfitBEP, "Auto Averaging Sell", retry_sell_after);
        }
      if(ask <= tp && tp > 0 && !closing_sell)
        {
         closing_sell = true; // kunci keputusan TP: terus ditutup walau harga bergerak
         CloseAll(POSITION_TYPE_SELL);
        }

      // TP di broker: samakan TP semua posisi dengan target basket. Dilewati jika
      // baru saja menambah posisi (BEP berubah, dihitung ulang tick berikutnya).
      int tp_synced = -1;
      if(InpUseBrokerTP && !closing_sell && !avg_sent)
         tp_synced = SyncBasketTP(POSITION_TYPE_SELL, tp, tp_sync_sell_after);

      dashboard += PosRow("SELL", IntegerToString(sell_count) + "/" + IntegerToString(InpMaxPositions), DoubleToString(sum_sell_volume, 2), DoubleToString(floating_sell, 2), closing_sell ? "menutup" : (sell_count < InpMaxPositions ? DoubleToString(next_sell_price, _Digits) : "maks"), DoubleToString(bep, _Digits), DoubleToString(tp, _Digits), tp_synced >= 0 ? IntegerToString(tp_synced) + "/" + IntegerToString(sell_count) : "-");
     }
   else
      dashboard += PosRow("SELL", "-", "", "", "", "", "", "");
     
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
      bool   avg_sent = false;

      // Buka Posisi Martingale Baru
      if(buy_count < InpMaxPositions && !closing_buy && last_buy_price > 0 && ask <= next_buy_price)
        {
         double new_lot = CalculateLot(initial_buy_lot * MathPow(InpLotMultiplier, buy_count));
         // TP perkiraan untuk posisi baru = target basket setelah posisi ini masuk
         double new_bep = (sum_buy_value + ask * new_lot) / (sum_buy_volume + new_lot);
         avg_sent = SendOrder(ORDER_TYPE_BUY, new_lot, ask, new_bep + InpTakeProfitBEP, "Auto Averaging Buy", retry_buy_after);
        }
      if(bid >= tp && tp > 0 && !closing_buy)
        {
         closing_buy = true; // kunci keputusan TP: terus ditutup walau harga bergerak
         CloseAll(POSITION_TYPE_BUY);
        }

      // TP di broker: samakan TP semua posisi dengan target basket. Dilewati jika
      // baru saja menambah posisi (BEP berubah, dihitung ulang tick berikutnya).
      int tp_synced = -1;
      if(InpUseBrokerTP && !closing_buy && !avg_sent)
         tp_synced = SyncBasketTP(POSITION_TYPE_BUY, tp, tp_sync_buy_after);

      dashboard += PosRow("BUY", IntegerToString(buy_count) + "/" + IntegerToString(InpMaxPositions), DoubleToString(sum_buy_volume, 2), DoubleToString(floating_buy, 2), closing_buy ? "menutup" : (buy_count < InpMaxPositions ? DoubleToString(next_buy_price, _Digits) : "maks"), DoubleToString(bep, _Digits), DoubleToString(tp, _Digits), tp_synced >= 0 ? IntegerToString(tp_synced) + "/" + IntegerToString(buy_count) : "-");
     }
   else
      dashboard += PosRow("BUY", "-", "", "", "", "", "", "");
     
   DrawDashboard(dashboard);
  }

// --- FUNGSI FILTER SIDEWAYS (dihitung ulang hanya saat candle baru) ---
// Semua nilai memakai candle yang sudah tertutup (shift 1) agar stabil.
// Jika data belum siap, cache lama dipertahankan dan dicoba lagi tick berikutnya.
void UpdateSidewaysFilter()
  {
   datetime current_bar = iTime(_Symbol, InpFilterTimeFrame, 0);
   if(current_bar == 0 || current_bar == filter_last_bar) return;

   // 1. Lebar Bollinger Bands relatif terhadap harga tengah (%)
   double upper[], middle[], lower[];
   if(CopyBuffer(bb_handle, 0, 1, 1, middle) <= 0 ||
      CopyBuffer(bb_handle, 1, 1, 1, upper)  <= 0 ||
      CopyBuffer(bb_handle, 2, 1, 1, lower)  <= 0 ||
      middle[0] <= 0) return;

   // 2. Kaufman Efficiency Ratio: jarak bersih / total jarak yang ditempuh
   double close[];
   ArraySetAsSeries(close, true);
   if(CopyClose(_Symbol, InpFilterTimeFrame, 1, InpERPeriod + 1, close) < InpERPeriod + 1) return;

   double net_move = MathAbs(close[0] - close[InpERPeriod]);
   double total_move = 0.0;
   for(int i = 0; i < InpERPeriod; i++)
      total_move += MathAbs(close[i] - close[i + 1]);

   // 3. ADX pada timeframe konteks (buffer 0 = ADX, 1 = +DI, 2 = -DI)
   //    ADX diambil 4 candle untuk mendeteksi arah (naik/turun 3 candle berturut)
   double adx[], di_plus[], di_minus[];
   ArraySetAsSeries(adx, true);
   if(CopyBuffer(adx_handle, 0, 1, 4, adx)      < 4  ||
      CopyBuffer(adx_handle, 1, 1, 1, di_plus)  <= 0 ||
      CopyBuffer(adx_handle, 2, 1, 1, di_minus) <= 0) return;

   // Semua data berhasil diambil: perbarui cache
   filter_bb_upper     = upper[0];
   filter_bb_middle    = middle[0];
   filter_bb_lower     = lower[0];
   filter_bb_width_pct = (upper[0] - lower[0]) / middle[0] * 100.0;
   filter_er_net       = net_move;
   filter_er_total     = total_move;
   filter_er           = (total_move > 0) ? net_move / total_move : 0.0;
   filter_adx          = adx[0];
   filter_di_plus      = di_plus[0];
   filter_di_minus     = di_minus[0];
   filter_di_spread    = MathAbs(di_plus[0] - di_minus[0]);
   filter_adx_rising   = (adx[0] > adx[1] && adx[1] > adx[2] && adx[2] > adx[3]);
   filter_adx_falling  = (adx[0] < adx[1] && adx[1] < adx[2] && adx[2] < adx[3]);

   filter_bb_ok  = (filter_bb_width_pct < InpMaxBBWidthPct);
   filter_er_ok  = (filter_er < InpMaxER);

   // Kondisi utama: DI spread kecil (responsif, smoothing tunggal).
   // Rem tambahan: ADX sedang membangun tren (naik 3 candle berturut di atas floor) -> tolak.
   bool adx_building_trend = (filter_adx_rising && filter_adx > InpADXRiseFloor);
   filter_adx_ok = (filter_di_spread < InpMaxDISpread) && !adx_building_trend;

   filter_last_bar = current_bar;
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
   news_calendar_fail = false;
   news_active_name = ""; news_active_time = 0;
   news_next_name = "";   news_next_time = 0;

   // Tester: kalender memang tidak ada -> bukan kegagalan, tidak menahan entry
   if(MQLInfoInteger(MQL_TESTER)) { news_calendar_ok = false; return; }

   string currencies[];
   int n_cur = StringSplit(InpNewsCurrencies, ',', currencies);
   if(n_cur <= 0) { news_calendar_ok = false; return; }

   datetime from = now - InpNewsMinutesAfter * 60;
   datetime to   = now + 24 * 3600;
   bool any_ok = false, any_cur = false;

   for(int c = 0; c < n_cur; c++)
     {
      string cur = currencies[c];
      StringTrimLeft(cur); StringTrimRight(cur);
      if(cur == "") continue;
      any_cur = true;

      MqlCalendarValue values[];
      ResetLastError();
      if(!CalendarValueHistory(values, from, to, NULL, cur))
        {
         // false tanpa kode error = kalender terbaca tetapi tidak ada berita di rentang ini
         if(GetLastError() == 0) any_ok = true;
         continue;
        }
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
   // Ada mata uang yang dipantau tetapi tidak satu pun terbaca = kalender gagal
   news_calendar_fail = (any_cur && !any_ok);
  }

// --- FUNGSI KIRIM ORDER ENTRY / AVERAGING (dengan jeda coba lagi) ---
// Lot TIDAK pernah diubah di sini. Jika order ditolak (termasuk karena margin),
// arah itu menunggu InpRetryDelaySec detik sebelum mencoba lagi dengan lot yang
// sama, supaya EA tidak mengirim order gagal di setiap tick.
// tp = harga TP yang dititipkan ke broker (0 = tanpa TP). Diabaikan jika
// InpUseBrokerTP = false atau jaraknya dari harga belum memenuhi syarat broker;
// dalam hal itu SyncBasketTP yang memasangnya di tick berikutnya.
bool SendOrder(ENUM_ORDER_TYPE type, double lot, double price, double tp, string label, datetime &retry_after)
  {
   datetime now = TimeCurrent();
   if(now < retry_after) return false;   // masih dalam jeda setelah kegagalan terakhir

   tp = InpUseBrokerTP ? NormalizeDouble(tp, _Digits) : 0.0;
   if(tp > 0)
     {
      double min_dist = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * _Point;
      double dist = (type == ORDER_TYPE_BUY) ? tp - SymbolInfoDouble(_Symbol, SYMBOL_BID)
                                             : SymbolInfoDouble(_Symbol, SYMBOL_ASK) - tp;
      if(dist <= min_dist) tp = 0.0;
     }
   else tp = 0.0;

   string wait_txt = " (dicoba lagi " + IntegerToString(InpRetryDelaySec) + " detik)";

   // Margin TIDAK dicek di sini: saat Buy dan Sell terbuka bersamaan, broker
   // sering hanya meminta margin kecil untuk sisi lawan, sehingga hitungan margin
   // penuh bisa salah menahan order. Broker yang memutuskan; jika ditolak, jeda
   // di bawah mencegah order gagal dikirim di setiap tick.
   bool sent = (type == ORDER_TYPE_BUY) ? trade.Buy(lot, _Symbol, price, 0, tp, label)
                                        : trade.Sell(lot, _Symbol, price, 0, tp, label);
   uint rc = trade.ResultRetcode();
   if(sent && (rc == TRADE_RETCODE_DONE || rc == TRADE_RETCODE_DONE_PARTIAL || rc == TRADE_RETCODE_PLACED))
      return true;

   Print("Gagal ", label, " lot ", DoubleToString(lot, 2), ": ", rc, " - ", trade.ResultRetcodeDescription(), wait_txt);
   retry_after = now + InpRetryDelaySec;
   return false;
  }

// --- FUNGSI SAMAKAN TP BROKER SEMUA POSISI SATU ARAH DENGAN TARGET BASKET ---
// Mengembalikan jumlah posisi yang TP-nya SUDAH sama dengan target (untuk dashboard).
// Posisi yang berbeda dikirimi perubahan TP secara ASYNC (cepat untuk basket besar);
// hasilnya terlihat di tick berikutnya, dan yang belum berubah dikirim ulang setelah
// jeda. SL posisi tidak diubah. Lot dan posisi tidak disentuh.
// Perubahan TIDAK dikirim jika target sudah terlalu dekat / terlewati harga: saat itu
// pemeriksaan TP oleh EA di OnTick yang menutup basket.
int SyncBasketTP(long pos_type, double target_tp, datetime &hold_until)
  {
   double tp = NormalizeDouble(target_tp, _Digits);
   if(tp <= 0) return 0;

   datetime now = TimeCurrent();
   bool may_send = (now >= hold_until);

   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID), ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double stops_dist  = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL)  * _Point;
   double freeze_dist = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_FREEZE_LEVEL) * _Point;
   bool   is_buy = (pos_type == POSITION_TYPE_BUY);

   // Target baru harus masih di depan harga sejauh syarat minimum broker
   bool tp_valid = (is_buy ? tp - bid : ask - tp) > MathMax(stops_dist, freeze_dist);

   int  matched = 0, sent = 0;
   bool failed = false;

   trade.SetAsyncMode(true);
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      long magic = PositionGetInteger(POSITION_MAGIC);
      if(magic != 0 && magic != (long)InpMagicNumber) continue;
      if(PositionGetInteger(POSITION_TYPE) != pos_type) continue;

      double cur_tp = PositionGetDouble(POSITION_TP);
      if(MathAbs(cur_tp - tp) < _Point * 0.5) { matched++; continue; }

      if(!may_send || !tp_valid || failed) continue;

      // TP lama sudah di dalam jarak beku broker -> perubahan pasti ditolak
      if(cur_tp > 0 && freeze_dist > 0 && (is_buy ? cur_tp - bid : ask - cur_tp) <= freeze_dist) continue;

      double cur_sl = PositionGetDouble(POSITION_SL);
      if(trade.PositionModify(ticket, cur_sl, tp))
         sent++;
      else
        {
         Print("Gagal kirim ubah TP posisi #", ticket, " ke ", DoubleToString(tp, _Digits), ": ",
               trade.ResultRetcode(), " - ", trade.ResultRetcodeDescription(),
               " (dicoba lagi ", InpRetryDelaySec, " detik)");
         failed = true;
        }
     }
   trade.SetAsyncMode(false);

   if(failed)        hold_until = now + InpRetryDelaySec;
   else if(sent > 0) hold_until = now + TP_SYNC_WAIT_SEC;

   return matched;
  }

// --- BROKER MENUTUP SATU POSISI LEWAT TP -> TUTUP SELURUH BASKET ARAH ITU ---
// Jika TP posisi tidak seragam (perubahan TP gagal / belum sempat), broker hanya
// menutup sebagian basket. Tanpa penanganan, sisa posisi dihitung sebagai basket
// baru yang lebih kecil dan urutan lot averaging bergeser. Karena itu satu saja
// posisi basket yang tertutup oleh TP broker dianggap "TP basket tersentuh":
// flag closing dinyalakan dan OnTick menutup sisanya (sama seperti TP oleh EA).
void OnTradeTransaction(const MqlTradeTransaction &trans, const MqlTradeRequest &request, const MqlTradeResult &result)
  {
   if(!InpUseBrokerTP || trans.type != TRADE_TRANSACTION_DEAL_ADD) return;

   ulong deal = trans.deal;
   if(deal == 0 || !HistoryDealSelect(deal)) return;
   if(HistoryDealGetString(deal, DEAL_SYMBOL) != _Symbol) return;
   if(HistoryDealGetInteger(deal, DEAL_ENTRY) != DEAL_ENTRY_OUT) return;
   if(HistoryDealGetInteger(deal, DEAL_REASON) != DEAL_REASON_TP) return;

   long deal_type = HistoryDealGetInteger(deal, DEAL_TYPE);
   long deal_msc  = HistoryDealGetInteger(deal, DEAL_TIME_MSC);
   long pos_id    = HistoryDealGetInteger(deal, DEAL_POSITION_ID);
   long magic     = HistoryDealGetInteger(deal, DEAL_MAGIC);

   // Magic posisi = magic deal pembukanya (deal penutup oleh server bisa bermagic lain)
   if(HistorySelectByPosition(pos_id) && HistoryDealsTotal() > 0)
      magic = HistoryDealGetInteger(HistoryDealGetTicket(0), DEAL_MAGIC);
   if(magic != 0 && magic != (long)InpMagicNumber) return;

   // Deal SELL menutup posisi BUY, dan sebaliknya
   long pos_type;
   if(deal_type == DEAL_TYPE_SELL)     pos_type = POSITION_TYPE_BUY;
   else if(deal_type == DEAL_TYPE_BUY) pos_type = POSITION_TYPE_SELL;
   else return;

   // Posisi tertua yang masih terbuka di arah itu. Jika ia dibuka SESUDAH deal TP
   // ini, deal tersebut milik basket sebelumnya (kabar terlambat) -> abaikan,
   // supaya basket baru tidak ikut ditutup.
   long oldest_msc = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      long pm = PositionGetInteger(POSITION_MAGIC);
      if(pm != 0 && pm != (long)InpMagicNumber) continue;
      if(PositionGetInteger(POSITION_TYPE) != pos_type) continue;
      long t = PositionGetInteger(POSITION_TIME_MSC);
      if(oldest_msc == 0 || t < oldest_msc) oldest_msc = t;
     }
   if(oldest_msc == 0 || deal_msc < oldest_msc) return;   // tidak ada sisa, atau kabar lama

   if(pos_type == POSITION_TYPE_BUY) closing_buy = true;
   else                              closing_sell = true;
   Print("TP broker menutup sebagian basket ", (pos_type == POSITION_TYPE_BUY ? "BUY" : "SELL"),
         " (deal #", deal, "): sisa posisi arah itu ditutup oleh EA");
  }

// --- FUNGSI LAPOR INPUT TIDAK VALID (dipakai OnInit) ---
int InputError(string msg)
  {
   Print("Input tidak valid: ", msg);
   Alert("EA AVG MARTINGALE - input tidak valid: ", msg);
   return(INIT_PARAMETERS_INCORRECT);
  }

// --- FUNGSI BACA SATU INPUT JAM, lapor jika formatnya salah ---
bool ReadTime(string name, string value, int &minutes)
  {
   if(ParseTime(value, minutes)) return true;
   InputError(name + " = \"" + value + "\" harus berformat HH:MM (00:00 s.d. 23:59)");
   return false;
  }

// --- FUNGSI PARSE JENDELA BLACKOUT "HH:MM-HH:MM" ---
// true = kosong (tidak dipakai) atau format sah; false = format salah.
bool ParseBlackout(string window, int idx)
  {
   blackout_start[idx] = -1; blackout_end[idx] = -1;
   StringTrimLeft(window); StringTrimRight(window);
   if(window == "") return true;

   string parts[];
   if(StringSplit(window, '-', parts) != 2) return false;

   int start_min = 0, end_min = 0;
   if(!ParseTime(parts[0], start_min) || !ParseTime(parts[1], end_min)) return false;

   blackout_start[idx] = start_min;
   blackout_end[idx]   = end_min;
   return true;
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

// --- FUNGSI KONVERSI WAKTU "HH:MM" -> menit ---
// false jika bukan dua angka dipisah ':' atau di luar 00:00 s.d. 23:59.
// (Sebelumnya tulisan yang salah, mis. "7.00", diam-diam dibaca 00:00.)
bool ParseTime(string time_str, int &minutes)
  {
   string arr[];
   if(StringSplit(time_str, ':', arr) != 2) return false;
   StringTrimLeft(arr[0]); StringTrimRight(arr[0]);
   StringTrimLeft(arr[1]); StringTrimRight(arr[1]);
   if(!IsDigits(arr[0]) || !IsDigits(arr[1])) return false;

   int h = (int)StringToInteger(arr[0]), m = (int)StringToInteger(arr[1]);
   if(h > 23 || m > 59) return false;

   minutes = h * 60 + m;
   return true;
  }

// --- true jika teks berisi 1-2 angka saja ---
bool IsDigits(string s)
  {
   int n = StringLen(s);
   if(n < 1 || n > 2) return false;
   for(int i = 0; i < n; i++)
     {
      ushort ch = StringGetCharacter(s, i);
      if(ch < '0' || ch > '9') return false;
     }
   return true;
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

// --- GAMBAR DASHBOARD SEBAGAI LABEL BERHURUF SAMA LEBAR (Consolas) ---
// Di belakang teks ada kotak latar polos agar tabel tidak bercampur dengan candle.
// Satu label per baris teks. Baris yang memuat "[X]" diberi warna peringatan;
// baris lanjutan (hasil lipatan) mengikuti warna baris di atasnya.
// Tidak digambar di Strategy Tester tanpa visualisasi; di tester visual
// paling banyak 4x per detik supaya backtest tidak lambat.
void DrawDashboard(string text)
  {
   if(MQLInfoInteger(MQL_TESTER))
     {
      if(!MQLInfoInteger(MQL_VISUAL_MODE)) return;
      static ulong last_ms = 0;
      ulong now_ms = GetTickCount64();
      if(now_ms - last_ms < 250) return;
      last_ms = now_ms;
     }

   string rows[];
   int n = StringSplit(text, '\n', rows);
   if(n > 0 && rows[n - 1] == "") n--;

   color  normal = (color)ChartGetInteger(0, CHART_COLOR_FOREGROUND);
   color  prev   = normal;
   string indent = Pad("", 20);

   // Ukuran satu huruf (piksel) diukur langsung, supaya jarak baris dan lebar
   // latar tetap pas di layar dengan skala tampilan (DPI) berapa pun.
   uint ch_w = 0, ch_h = 0;
   if(!TextSetFont(DASH_FONT, -InpDashFontSize * 10) || !TextGetSize("M", ch_w, ch_h) || ch_w == 0 || ch_h == 0)
     {
      ch_w = (uint)MathRound(InpDashFontSize * 0.8);
      ch_h = (uint)MathRound(InpDashFontSize * 1.5);
     }
   int line_h = (int)ch_h + 2;

   int max_len = 0;
   for(int r = 0; r < n; r++) max_len = MathMax(max_len, StringLen(rows[r]));

   // Latar polos di belakang tabel, supaya tulisan tidak bercampur dengan candle.
   // Harus dibuat SEBELUM label teks: objek yang dibuat lebih dulu digambar lebih
   // bawah. Jika latar hilang sementara label masih ada, semuanya dihapus dan
   // dibuat ulang dengan urutan yang benar.
   string bg = DASH_PREFIX + "BG";
   if(ObjectFind(0, bg) < 0)
     {
      ObjectsDeleteAll(0, DASH_PREFIX);
      ObjectCreate(0, bg, OBJ_RECTANGLE_LABEL, 0, 0, 0);
      ObjectSetInteger(0, bg, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(0, bg, OBJPROP_XDISTANCE, 4);
      ObjectSetInteger(0, bg, OBJPROP_YDISTANCE, 20);
      ObjectSetInteger(0, bg, OBJPROP_BORDER_TYPE, BORDER_FLAT);
      ObjectSetInteger(0, bg, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, bg, OBJPROP_HIDDEN, true);
      ObjectSetInteger(0, bg, OBJPROP_BACK, false);
     }
   color bg_color = (InpDashBgColor == clrNONE) ? (color)ChartGetInteger(0, CHART_COLOR_BACKGROUND) : InpDashBgColor;
   ObjectSetInteger(0, bg, OBJPROP_BGCOLOR, bg_color);
   ObjectSetInteger(0, bg, OBJPROP_COLOR, (color)ChartGetInteger(0, CHART_COLOR_GRID));
   ObjectSetInteger(0, bg, OBJPROP_XSIZE, max_len * (int)ch_w + 14);
   ObjectSetInteger(0, bg, OBJPROP_YSIZE, n * line_h + 12);

   for(int i = 0; i < n; i++)
     {
      string name = DASH_PREFIX + IntegerToString(i);
      if(ObjectFind(0, name) < 0)
        {
         ObjectCreate(0, name, OBJ_LABEL, 0, 0, 0);
         ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
         ObjectSetInteger(0, name, OBJPROP_ANCHOR, ANCHOR_LEFT_UPPER);
         ObjectSetInteger(0, name, OBJPROP_XDISTANCE, 10);
         ObjectSetString(0, name, OBJPROP_FONT, DASH_FONT);
         ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
         ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
         ObjectSetInteger(0, name, OBJPROP_BACK, false);
        }

      color c = normal;
      if(StringFind(rows[i], "[X]") >= 0)                    c = InpDashAlertColor;
      else if(i > 0 && StringSubstr(rows[i], 0, 20) == indent) c = prev;
      prev = c;

      ObjectSetInteger(0, name, OBJPROP_YDISTANCE, 26 + i * line_h);
      ObjectSetInteger(0, name, OBJPROP_FONTSIZE, InpDashFontSize);
      ObjectSetInteger(0, name, OBJPROP_COLOR, c);
      ObjectSetString(0, name, OBJPROP_TEXT, rows[i] == "" ? " " : rows[i]);
     }

   // Hapus label sisa jika jumlah baris berkurang
   for(int j = n; ; j++)
     {
      string name = DASH_PREFIX + IntegerToString(j);
      if(ObjectFind(0, name) < 0) break;
      ObjectDelete(0, name);
     }

   ChartRedraw(0);
  }

// --- TAMBAH SPASI DI KANAN SAMPAI LEBAR n (minimal satu spasi pemisah) ---
string Pad(string s, int n)
  {
   if(n > 0 && StringLen(s) >= n) return s + " ";
   while(StringLen(s) < n) s += " ";
   return s;
  }

// --- LIPAT TEKS PANJANG: baris lanjutan diawali indent ---
string Wrap(string text, int width, string indent)
  {
   string out = "";
   while(StringLen(text) > width)
     {
      int cut = width;
      for(int k = width; k > width / 2; k--)
         if(StringGetCharacter(text, k) == ' ') { cut = k; break; }
      out += StringSubstr(text, 0, cut) + "\n" + indent;
      text = StringSubstr(text, cut);
      StringTrimLeft(text);
     }
   return out + text;
  }

// --- SATU BARIS TABEL SYARAT: label (14) | status (6) | keterangan (42) ---
string Row(string label, string status, string value)
  {
   return Pad(label, 14) + Pad(status, 6) + Wrap(value, 42, Pad("", 20)) + "\n";
  }

// --- SATU BARIS TABEL POSISI ---
string PosRow(string arah, string pos, string lot, string fl, string next, string bep, string tp, string tp_broker)
  {
   return Pad(arah, 5) + Pad(pos, 6) + Pad(lot, 7) + Pad(fl, 10) + Pad(next, 9) + Pad(bep, 9) + Pad(tp, 9) + tp_broker + "\n";
  }

// --- TANDA STATUS UNTUK DASHBOARD ---
string Mark(bool ok)
  {
   return ok ? "[OK]" : "[X]";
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
