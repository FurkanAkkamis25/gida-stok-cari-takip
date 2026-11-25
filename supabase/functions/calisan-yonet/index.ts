// Çalışan hesabı açma, şifre sıfırlama ve silme. Bu işlemler yönetici anahtarı gerektirdiği için
// uygulamada değil sunucuda çalışır. Her istekte, çağıranın aynı firmanın aktif patronu
// olduğu doğrulanır. Kapatma ve rol değiştirme ise uygulamadan, RLS kurallarıyla yapılır.
import { createClient } from "npm:@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const yanit = (govde: unknown, durum = 200) =>
  new Response(JSON.stringify(govde), {
    status: durum,
    headers: { ...cors, "Content-Type": "application/json" },
  });
const hata = (mesaj: string, durum = 400) => yanit({ hata: mesaj }, durum);

Deno.serve(async (istek) => {
  if (istek.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (istek.method !== "POST") return hata("Geçersiz istek", 405);

  const url = Deno.env.get("SUPABASE_URL")!;
  const yonetici = createClient(url, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  // Çağıranı doğrula
  const belirtec = (istek.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "");
  const { data: oturum, error: oturumHatasi } = await yonetici.auth.getUser(belirtec);
  if (oturumHatasi || !oturum.user) return hata("Oturum geçersiz", 401);

  const { data: patron } = await yonetici
    .from("kullanici")
    .select("firma_id, rol, aktif")
    .eq("id", oturum.user.id)
    .maybeSingle();
  if (!patron || !patron.aktif || patron.rol !== "patron") {
    return hata("Bu işlem için yetkiniz yok", 403);
  }

  let g: Record<string, string>;
  try {
    g = await istek.json();
  } catch {
    return hata("Geçersiz istek");
  }
  const sifre = g.sifre ?? "";
  if (["ekle", "sifre_sifirla"].includes(g.eylem) && sifre.length < 8) {
    return hata("Şifre en az 8 karakter olmalı");
  }

  if (g.eylem === "ekle") {
    const eposta = (g.eposta ?? "").trim().toLowerCase();
    const adSoyad = (g.ad_soyad ?? "").trim();
    if (!eposta.includes("@")) return hata("Geçerli bir e-posta girin");
    if (!adSoyad) return hata("Ad soyad gerekli");
    if (!["patron", "satis", "depo", "ozel"].includes(g.rol)) return hata("Geçersiz rol");
    if (g.rol === "ozel") {
      const { data: ozelRol } = await yonetici
        .from("calisan_rolu")
        .select("id")
        .eq("id", g.rol_id ?? "")
        .eq("firma_id", patron.firma_id)
        .maybeSingle();
      if (!ozelRol) return hata("Rol bulunamadı");
    }

    const { data: yeni, error } = await yonetici.auth.admin.createUser({
      email: eposta,
      password: sifre,
      email_confirm: true,
    });
    if (error || !yeni.user) {
      const zatenVar = /already|registered|exists/i.test(error?.message ?? "");
      return hata(zatenVar ? "Bu e-posta ile bir hesap zaten var" : "Hesap oluşturulamadı");
    }
    const { error: ekleme } = await yonetici.from("kullanici").insert({
      id: yeni.user.id,
      firma_id: patron.firma_id,
      ad_soyad: adSoyad,
      rol: g.rol,
      ...(g.rol === "ozel" ? { rol_id: g.rol_id } : {}),
    });
    if (ekleme) {
      // Firmaya bağlanamayan hesap (ör. lisans limiti) açık kalmasın
      await yonetici.auth.admin.deleteUser(yeni.user.id);
      return hata(ekleme.message.includes("limit") ? "Lisanstaki kullanıcı limitine ulaşıldı" : "Çalışan eklenemedi");
    }
    return yanit({ id: yeni.user.id });
  }

  if (g.eylem === "sifre_sifirla") {
    // Yalnızca kendi firmasının çalışanı
    const { data: calisan } = await yonetici
      .from("kullanici")
      .select("id")
      .eq("id", g.kullanici_id ?? "")
      .eq("firma_id", patron.firma_id)
      .is("silinme", null)
      .maybeSingle();
    if (!calisan) return hata("Çalışan bulunamadı", 404);
    const { error } = await yonetici.auth.admin.updateUserById(calisan.id, { password: sifre });
    if (error) return hata("Şifre değiştirilemedi");
    return yanit({ tamam: true });
  }

  if (g.eylem === "sil") {
    if (g.kullanici_id === oturum.user.id) return hata("Kendi hesabınızı silemezsiniz");
    // Yalnızca kendi firmasının çalışanı
    const { data: calisan } = await yonetici
      .from("kullanici")
      .select("id, aktif")
      .eq("id", g.kullanici_id ?? "")
      .eq("firma_id", patron.firma_id)
      .is("silinme", null)
      .maybeSingle();
    if (!calisan) return hata("Çalışan bulunamadı", 404);

    // Önce erişim kapanır (son yönetici kuralı burada devreye girer)
    const { error: isaretleme } = await yonetici
      .from("kullanici")
      .update({ aktif: false, silinme: new Date().toISOString() })
      .eq("id", calisan.id);
    if (isaretleme) {
      return hata(isaretleme.message.includes("yönetici") ? isaretleme.message : "Çalışan silinemedi");
    }
    // Yumuşak silme: e-posta ve oturumlar temizlenir, işlem kayıtlarının bağlı olduğu satır kalır
    const { error } = await yonetici.auth.admin.deleteUser(calisan.id, true);
    if (error) {
      await yonetici.from("kullanici").update({ aktif: calisan.aktif, silinme: null }).eq("id", calisan.id);
      return hata("Çalışan silinemedi");
    }
    return yanit({ tamam: true });
  }

  return hata("Geçersiz istek");
});
