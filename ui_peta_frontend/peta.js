// ui_peta_frontend/peta.js
// Komponen peta FoodRescue untuk Streamlit Components v2 (Peran 2).
// Tiga mode dalam satu modul:
//   "pilih"   - pilih lokasi dengan menggeser peta di bawah pin
//   "driver"  - peta navigasi driver yang mengikuti GPS dan mengirim posisinya
//   "tawaran" - notifikasi order: hitung mundur, peta mini rute, terima/lewati

// Disimpan di window karena Streamlit memanggil fungsi ini setiap rerun, padahal
// peta tidak boleh dibuat ulang: setiap pemuatan peta dihitung tagihan Google.
const G = (window.__foodrescuePeta ??= {
  instansi: new WeakMap(),
  maps: null,
  Penanda: null,
});

const WARNA = { hijau: "#173B32", aksen: "#1FA971" };
const PUSAT_AWAL = { lat: -6.2, lng: 106.8167 }; // Jakarta, sebelum lokasi diketahui
const BATAS_KIRIM_METER = 50;
const DETAK_MS = 30000; // posisi dikirim ulang supaya driver tetap dianggap online

const GAYA_PETA = [
  { elementType: "geometry", stylers: [{ color: "#eef3f0" }] },
  { elementType: "labels.icon", stylers: [{ visibility: "off" }] },
  { elementType: "labels.text.fill", stylers: [{ color: "#5f6f68" }] },
  { elementType: "labels.text.stroke", stylers: [{ color: "#ffffff" }, { weight: 3 }] },
  { featureType: "poi", stylers: [{ visibility: "off" }] },
  {
    featureType: "poi.park",
    elementType: "geometry",
    stylers: [{ visibility: "on" }, { color: "#d9eadf" }],
  },
  { featureType: "transit", stylers: [{ visibility: "off" }] },
  { featureType: "road", elementType: "geometry", stylers: [{ color: "#ffffff" }] },
  { featureType: "road.highway", elementType: "geometry", stylers: [{ color: "#e1eee6" }] },
  { featureType: "water", elementType: "geometry", stylers: [{ color: "#cde6ea" }] },
  {
    featureType: "administrative",
    elementType: "geometry.stroke",
    stylers: [{ color: "#c9d8cf" }],
  },
];

const IKON = {
  toko: '<svg viewBox="0 0 24 24"><path d="M4 9.5 5.6 4h12.8L20 9.5V20H4zM4 9.5c0 1.4 1.1 2.5 2.7 2.5s2.6-1.1 2.6-2.5c0 1.4 1.2 2.5 2.7 2.5s2.7-1.1 2.7-2.5c0 1.4 1.1 2.5 2.6 2.5S20 10.9 20 9.5M9.5 20v-5h5v5"/></svg>',
  rumah: '<svg viewBox="0 0 24 24"><path d="M4 11 12 4l8 7v9h-5v-6H9v6H4z"/></svg>',
  bidik:
    '<svg viewBox="0 0 24 24"><circle cx="12" cy="12" r="4"/><path d="M12 2v4M12 18v4M2 12h4M18 12h4"/></svg>',
  pin: '<svg viewBox="0 0 24 32"><path d="M12 31s10-11.2 10-19a10 10 0 0 0-20 0c0 7.8 10 19 10 19z"/><circle cx="12" cy="12" r="4"/></svg>',
};

// ---------- format angka (Indonesia) ----------
const angka = new Intl.NumberFormat("id-ID", { maximumFractionDigits: 1 });
const rupiah = (n) => `Rp${new Intl.NumberFormat("id-ID").format(n)}`;
const jarak = (m) => (m < 1000 ? `${Math.round(m)} m` : `${angka.format(m / 1000)} km`);
const durasi = (detik) => {
  const mnt = Math.max(1, Math.round(detik / 60));
  return mnt < 60 ? `${mnt} mnt` : `${Math.floor(mnt / 60)} j ${mnt % 60} mnt`;
};
const berat = (g) => (g < 1000 ? `${g} g` : `${angka.format(g / 1000)} kg`);

// ---------- DOM (teks selalu lewat textContent: alamat diketik user) ----------
function el(tag, kelas = "", teks) {
  const e = document.createElement(tag);
  if (kelas) e.className = kelas;
  if (teks != null) e.textContent = teks;
  return e;
}

function ikon(nama) {
  const s = el("span", "frp-ikon");
  s.innerHTML = IKON[nama]; // SVG tetap dari modul ini, bukan data user
  s.setAttribute("aria-hidden", "true");
  return s;
}

function tombol(kelas, ...isi) {
  const b = el("button", `frp-btn ${kelas}`);
  b.type = "button";
  b.append(...isi);
  return b;
}

// ---------- Google Maps ----------
function muatMaps(kunci) {
  if (!G.maps) {
    // Bootstrap loader resmi Google Maps (dynamic library import), disalin apa adanya.
    // prettier-ignore
    ((g)=>{var h,a,k,p="The Google Maps JavaScript API",c="google",l="importLibrary",q="__ib__",m=document,b=window;b=b[c]||(b[c]={});var d=b.maps||(b.maps={}),r=new Set,e=new URLSearchParams,u=()=>h||(h=new Promise(async(f,n)=>{await (a=m.createElement("script"));e.set("libraries",[...r]+"");for(k in g)e.set(k.replace(/[A-Z]/g,t=>"_"+t[0].toLowerCase()),g[k]);e.set("callback",c+".maps."+q);a.src=`https://maps.${c}apis.com/maps/api/js?`+e;d[q]=f;a.onerror=()=>h=n(Error(p+" could not load."));a.nonce=m.querySelector("script[nonce]")?.nonce||"";m.head.append(a)}));d[l]?console.warn(p+" only loads once. Ignoring:",g):d[l]=(f,...n)=>r.add(f)&&u().then(()=>d[l](f,...n))})({
      key: kunci,
      v: "weekly",
      language: "id",
      region: "ID",
    });
    G.maps = Promise.all(["maps", "geometry"].map((lib) => google.maps.importLibrary(lib)));
  }
  return G.maps;
}

function buatPeta(wadah, opsi = {}) {
  return new google.maps.Map(wadah, {
    center: PUSAT_AWAL,
    zoom: 15,
    styles: GAYA_PETA,
    disableDefaultUI: true,
    clickableIcons: false,
    gestureHandling: "greedy",
    ...opsi,
  });
}

// Penanda HTML sendiri (OverlayView) supaya tidak butuh Map ID dan tetap bisa diberi gaya.
function penanda(peta, posisi, elemen) {
  if (!G.Penanda) {
    G.Penanda = class extends google.maps.OverlayView {
      constructor(pos, isi) {
        super();
        this.pos = pos;
        this.isi = isi;
      }
      onAdd() {
        this.getPanes().overlayMouseTarget.appendChild(this.isi);
      }
      draw() {
        const titik = new google.maps.LatLng(this.pos.lat, this.pos.lng);
        const p = this.getProjection()?.fromLatLngToDivPixel(titik);
        if (p) this.isi.style.transform = `translate(${p.x}px, ${p.y}px)`;
      }
      onRemove() {
        this.isi.remove();
      }
      pindah(pos) {
        this.pos = pos;
        this.draw();
      }
    };
  }
  const m = new G.Penanda(posisi, elemen);
  m.setMap(peta);
  return m;
}

function elPenanda(jenis) {
  const luar = el("div", "frp-penanda");
  if (jenis === "driver") {
    luar.append(el("span", "frp-denyut"), el("span", "frp-titik-driver"));
  } else {
    const pin = el("div", `frp-pin frp-pin-${jenis}`);
    pin.append(ikon(jenis === "merchant" ? "toko" : "rumah"));
    luar.append(pin);
  }
  return luar;
}

// Ruas ke merchant putus-putus, ruas ke customer garis tebal.
function gambarRuas(inst, legs) {
  (inst.garis ?? []).forEach((g) => g.setMap(null));
  inst.garis = [];
  legs.forEach((leg, i) => {
    const path = google.maps.geometry.encoding.decodePath(leg.polyline || "");
    if (!path.length) return;
    const peta = inst.peta;
    if (legs.length > 1 && i === 0) {
      const garis = { path: "M 0,-1 0,1", strokeOpacity: 1, strokeColor: WARNA.aksen, scale: 3 };
      inst.garis.push(
        new google.maps.Polyline({
          map: peta,
          path,
          strokeOpacity: 0,
          icons: [{ icon: garis, offset: "0", repeat: "14px" }],
        }),
      );
    } else {
      inst.garis.push(
        new google.maps.Polyline({ map: peta, path, strokeColor: "#ffffff", strokeWeight: 9 }),
        new google.maps.Polyline({ map: peta, path, strokeColor: WARNA.hijau, strokeWeight: 5 }),
      );
    }
  });
}

function bingkai(peta, titik) {
  const batas = new google.maps.LatLngBounds();
  titik.filter(Boolean).forEach((p) => batas.extend(p));
  if (!batas.isEmpty()) peta.fitBounds(batas, 56);
}

// ---------- GPS driver ----------
function mulaiGps(inst) {
  if (inst.watchId != null) return;
  if (!navigator.geolocation) {
    inst.gps.textContent = "Browser ini tidak mendukung GPS.";
    return;
  }
  inst.watchId = navigator.geolocation.watchPosition(
    (p) => {
      const posisi = { lat: p.coords.latitude, lng: p.coords.longitude };
      inst.gps.hidden = true;
      if (inst.titikDriver) inst.titikDriver.pindah(posisi);
      else inst.titikDriver = penanda(inst.peta, posisi, elPenanda("driver"));
      if (inst.ikuti) inst.peta.panTo(posisi);
      inst.posisi = posisi;
      const jauh =
        !inst.terkirim ||
        google.maps.geometry.spherical.computeDistanceBetween(inst.terkirim, posisi) >=
          BATAS_KIRIM_METER;
      if (jauh) kirimPosisi(inst);
    },
    () => {
      inst.gps.hidden = false;
      inst.gps.textContent = "Izinkan akses lokasi di browser agar bisa menerima order.";
    },
    { enableHighAccuracy: true, maximumAge: 10000, timeout: 20000 },
  );
  inst.detak = setInterval(() => detak(inst), 5000);
}

function detak(inst) {
  if (inst.posisi && Date.now() - (inst.waktuKirim ?? 0) >= DETAK_MS) kirimPosisi(inst);
}

function kirimPosisi(inst) {
  inst.terkirim = inst.posisi;
  inst.waktuKirim = Date.now();
  inst.kirim("posisi", { ...inst.posisi, t: inst.waktuKirim });
}

function tampilkanRute(inst, rute) {
  (inst.penanda ?? []).forEach((p) => p.setMap(null));
  inst.penanda = [];
  gambarRuas(inst, rute?.legs ?? []);
  inst.chip.className = "frp-chip";
  if (!rute) {
    inst.chip.textContent = "Menunggu order";
    inst.tujuan.textContent = "Siap menerima order";
    inst.alamat.textContent = "Biarkan halaman ini terbuka agar notifikasi order bisa masuk.";
    inst.ringkas.textContent = "";
    return;
  }
  const keMerchant = rute.status === "ke_merchant";
  const { merchant, customer } = rute.titik;
  if (keMerchant) inst.penanda.push(penanda(inst.peta, merchant, elPenanda("merchant")));
  inst.penanda.push(penanda(inst.peta, customer, elPenanda("customer")));
  inst.chip.classList.add(keMerchant ? "frp-chip-merchant" : "frp-chip-customer");
  inst.chip.textContent = keMerchant ? "Menuju merchant" : "Menuju customer";
  inst.tujuan.textContent = rute.tujuan?.nama ?? "";
  inst.alamat.textContent = rute.tujuan?.alamat ?? "";
  const leg = rute.legs?.[0];
  inst.ringkas.textContent = leg
    ? `${jarak(leg.jarak_meter)} · ${durasi(leg.durasi_detik)} ke tujuan berikutnya`
    : "";
  inst.ikuti = false;
  bingkai(inst.peta, [inst.posisi, keMerchant ? merchant : null, customer]);
}

// ---------- kartu tawaran ----------
const KELILING_CINCIN = 2 * Math.PI * 19;

function baris(jenis, judul, alamat, leg) {
  const li = el("li", `frp-ruas-${jenis}`);
  const teks = el("div");
  teks.append(el("strong", "", judul), el("span", "frp-redup", alamat ?? ""));
  const info = leg ? `${jarak(leg.jarak_meter)} · ${durasi(leg.durasi_detik)}` : "";
  li.append(el("i", "frp-ruas-titik"), teks, el("span", "frp-ruas-jarak", info));
  return li;
}

function isiTawaran(inst, t) {
  inst.uang.textContent = rupiah(t.pendapatan);
  inst.total.textContent = `${jarak(t.jarak_meter)} · ${durasi(t.durasi_detik)}`;
  const [keMerchant, keCustomer] = t.legs;
  inst.ruas.replaceChildren(
    baris("merchant", `Ambil di ${t.nama_merchant}`, t.alamat_merchant, keMerchant),
    baris("customer", "Antar ke customer", t.alamat_antar, keCustomer),
  );
  inst.makanan.replaceChildren(el("strong", "", `${t.nama_menu} × ${t.jumlah}`));
  if (t.kategori) inst.makanan.append(el("span", "frp-redup", t.kategori));
  const teksBerat = t.berat_total_gram ? berat(t.berat_total_gram) : "Berat belum diisi";
  inst.makanan.append(el("span", "frp-chip", teksBerat));

  gambarRuas(inst, t.legs);
  const { driver, merchant, customer } = t.titik;
  penanda(inst.peta, driver, elPenanda("driver"));
  penanda(inst.peta, merchant, elPenanda("merchant"));
  penanda(inst.peta, customer, elPenanda("customer"));
  bingkai(inst.peta, [driver, merchant, customer]);
}

function hitungMundur(inst) {
  const sisa = Math.max(0, Math.round((inst.batas - Date.now()) / 1000));
  inst.detik.textContent = sisa;
  inst.cincinIsi.style.strokeDasharray = KELILING_CINCIN;
  inst.cincinIsi.style.strokeDashoffset = KELILING_CINCIN * (1 - sisa / inst.batasDetik);
  inst.kartu.classList.toggle("frp-genting", sisa <= 10);
  if (sisa === 0) {
    inst.kartu.classList.add("frp-habis");
    inst.label.textContent = "Waktu habis, order dialihkan";
    inst.lewati.disabled = inst.terima.disabled = true;
    clearInterval(inst.hitung);
    inst.hitung = null;
  }
}

// ---------- tiap mode: BANGUN sekali, PERBARUI setiap rerun ----------
const BANGUN = {
  pilih(akar, inst) {
    const kartu = el("div", "frp-kartu frp-mode-pilih");
    const wadah = el("div", "frp-peta");
    const pin = el("div", "frp-pin-tengah");
    pin.append(ikon("pin"));
    const gps = tombol("frp-btn-ghost", ikon("bidik"), "Lokasi saya");
    inst.koordinat = el("span", "frp-koordinat");
    inst.pakai = tombol("frp-btn-utama", "Pakai lokasi ini");
    const bawah = el("div", "frp-bawah");
    bawah.append(gps, inst.koordinat, inst.pakai);
    kartu.append(wadah, pin, bawah);
    akar.append(kartu);

    inst.peta = buatPeta(wadah, { zoom: 16 });
    const siapPakai = () => {
      inst.pakai.disabled = false;
      inst.pakai.textContent = "Pakai lokasi ini";
    };
    inst.peta.addListener("dragstart", () => {
      kartu.classList.add("frp-geser");
      siapPakai();
    });
    inst.peta.addListener("idle", () => {
      kartu.classList.remove("frp-geser");
      const c = inst.peta.getCenter();
      inst.koordinat.textContent = `${c.lat().toFixed(5)}, ${c.lng().toFixed(5)}`;
    });
    gps.onclick = () => {
      if (!navigator.geolocation) return;
      inst.koordinat.textContent = "Mencari lokasi…";
      navigator.geolocation.getCurrentPosition(
        (p) => {
          inst.peta.panTo({ lat: p.coords.latitude, lng: p.coords.longitude });
          inst.peta.setZoom(17);
          siapPakai();
        },
        () => (inst.koordinat.textContent = "Izin lokasi ditolak browser"),
        { enableHighAccuracy: true, timeout: 10000 },
      );
    };
    inst.pakai.onclick = () => {
      const c = inst.peta.getCenter();
      inst.kirim("lokasi", { lat: c.lat(), lng: c.lng() });
      inst.pakai.disabled = true;
      inst.pakai.textContent = "Lokasi tersimpan";
    };
  },

  driver(akar, inst) {
    const kartu = el("div", "frp-kartu frp-mode-driver");
    const wadah = el("div", "frp-peta");
    const panel = el("div", "frp-panel");
    inst.chip = el("span", "frp-chip");
    inst.tujuan = el("strong", "frp-tujuan");
    inst.alamat = el("span", "frp-alamat");
    inst.ringkas = el("span", "frp-ringkas");
    panel.append(inst.chip, inst.tujuan, inst.alamat, inst.ringkas);
    const ikuti = el("button", "frp-bulat");
    ikuti.type = "button";
    ikuti.title = "Ikuti posisi saya";
    ikuti.append(ikon("bidik"));
    inst.gps = el("div", "frp-gps", "Mencari sinyal GPS…");
    kartu.append(wadah, panel, ikuti, inst.gps);
    akar.append(kartu);

    inst.peta = buatPeta(wadah, { zoom: 16 });
    inst.ikuti = true;
    inst.peta.addListener("dragstart", () => {
      inst.ikuti = false;
      ikuti.classList.add("frp-redup");
    });
    ikuti.onclick = () => {
      inst.ikuti = true;
      ikuti.classList.remove("frp-redup");
      if (inst.posisi) {
        inst.peta.panTo(inst.posisi);
        inst.peta.setZoom(17);
      }
    };
  },

  tawaran(akar, inst) {
    const kartu = el("div", "frp-kartu frp-mode-tawaran");
    const atas = el("div", "frp-atas");
    const cincin = el("div", "frp-cincin");
    cincin.innerHTML =
      '<svg viewBox="0 0 44 44" aria-hidden="true"><circle class="frp-cincin-dasar" cx="22" cy="22" r="19"/><circle class="frp-cincin-isi" cx="22" cy="22" r="19"/></svg>';
    inst.detik = el("span", "frp-detik");
    cincin.append(inst.detik);
    const judul = el("div", "frp-judul");
    inst.label = el("span", "frp-label", "Order baru masuk");
    inst.uang = el("strong", "frp-uang");
    judul.append(inst.label, inst.uang);
    inst.total = el("span", "frp-chip");
    atas.append(cincin, judul, inst.total);

    const wadah = el("div", "frp-peta frp-peta-mini");
    inst.ruas = el("ol", "frp-ruas");
    inst.makanan = el("div", "frp-makanan");
    inst.lewati = tombol("frp-btn-ghost", "Lewati");
    inst.terima = tombol("frp-btn-utama", "Terima order");
    const aksi = el("div", "frp-aksi");
    aksi.append(inst.lewati, inst.terima);
    kartu.append(atas, wadah, inst.ruas, inst.makanan, aksi);
    akar.append(kartu);

    inst.kartu = kartu;
    inst.cincinIsi = cincin.querySelector(".frp-cincin-isi");
    inst.peta = buatPeta(wadah, { gestureHandling: "none", keyboardShortcuts: false });
    const pilih = (nilai) => {
      inst.lewati.disabled = inst.terima.disabled = true;
      inst.picu("aksi", nilai);
    };
    inst.lewati.onclick = () => pilih("lewati");
    inst.terima.onclick = () => pilih("terima");
  },
};

const PERBARUI = {
  pilih(inst, data) {
    if (inst.sudahDipusatkan) return;
    inst.sudahDipusatkan = true;
    if (data.lokasi) {
      inst.peta.setCenter(data.lokasi);
      inst.pakai.disabled = true;
      inst.pakai.textContent = "Lokasi tersimpan";
    }
  },

  driver(inst, data) {
    mulaiGps(inst);
    detak(inst); // juga dari sini: interval bisa direset saat Streamlit membersihkan
    const sidik = JSON.stringify(data.rute ?? null);
    if (sidik === inst.sidik) return; // data sama, jangan gambar ulang
    inst.sidik = sidik;
    tampilkanRute(inst, data.rute);
  },

  tawaran(inst, data) {
    const t = data.tawaran;
    inst.batas = Date.now() + t.sisa_detik * 1000; // selalu ikut jam server
    inst.batasDetik = t.batas_detik;
    if (inst.idTerisi !== t.id) {
      inst.idTerisi = t.id;
      isiTawaran(inst, t);
    }
    if (!inst.hitung) {
      hitungMundur(inst);
      if (!inst.kartu.classList.contains("frp-habis")) {
        inst.hitung = setInterval(() => hitungMundur(inst), 1000);
      }
    }
  },
};

function berhenti(inst) {
  if (inst.watchId != null) navigator.geolocation.clearWatch(inst.watchId);
  clearInterval(inst.detak);
  clearInterval(inst.hitung);
  inst.watchId = inst.detak = inst.hitung = null;
}

function pesanKunci() {
  const kotak = el("div", "frp-kosong");
  kotak.append(
    "Peta belum aktif. Isi ",
    el("code", "", "GOOGLE_MAPS_BROWSER_KEY"),
    " di ",
    el("code", "", ".streamlit/secrets.toml"),
    ", lalu jalankan ulang aplikasi.",
  );
  return kotak;
}

export default function (component) {
  const { data, parentElement, setStateValue, setTriggerValue } = component;
  const akar = parentElement.querySelector(".frp");
  if (!akar) return () => {};
  if (!data?.kunci) {
    akar.replaceChildren(pesanKunci());
    return () => {};
  }

  let inst = G.instansi.get(akar);
  if (!inst || inst.mode !== data.mode) {
    inst = { mode: data.mode };
    G.instansi.set(akar, inst);
    akar.replaceChildren();
    inst.siap = muatMaps(data.kunci).then(() => BANGUN[data.mode](akar, inst));
    inst.siap.catch(() =>
      akar.replaceChildren(
        el("div", "frp-kosong", "Google Maps gagal dimuat. Periksa koneksi dan API key."),
      ),
    );
  }
  inst.kirim = setStateValue;
  inst.picu = setTriggerValue;
  inst.siap.then(() => PERBARUI[data.mode](inst, data)).catch(() => {});
  return () => berhenti(inst);
}
