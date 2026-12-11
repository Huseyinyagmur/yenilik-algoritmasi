# Çarşı — modül bağımlılık grafiği

Bu dosya `ruby uygulama.rb grafik` ile üretilir. Kesikli ok (`-.->`) dağıtım birimi sınırını geçen,
yani ağ atlamasına dönüşen çağrıdır; etiket istek başına çağrı sayısıdır. Sarı düğüm: karar modeli
karar vermedi, insan mimar incelemeli.

> Henüz data/kararlar.json yok: yalnızca önce grafiği. `ruby uygulama.rb olc` sonrası tekrar çalıştır.

### Önce-A: monolit (1 dağıtım birimi)

```mermaid
flowchart LR
  subgraph monolit_birim["monolit (monolit)"]
    katalog["katalog<br/>Vitrin · 6/hf"]:::monolit
    arama["arama<br/>Vitrin · 9/hf"]:::monolit
    yorum["yorum<br/>Vitrin · 3/hf"]:::monolit
    sepet["sepet<br/>Sepet-Odeme · 7/hf"]:::monolit
    odeme["odeme<br/>Sepet-Odeme · 4/hf"]:::monolit
    kampanya["kampanya<br/>Sepet-Odeme · 12/hf"]:::monolit
    siparis["siparis<br/>Lojistik · 5/hf"]:::monolit
    stok["stok<br/>Lojistik · 4/hf"]:::monolit
    kargo["kargo<br/>Lojistik · 3/hf"]:::monolit
    kullanici["kullanici<br/>Platform · 2/hf"]:::monolit
    bildirim["bildirim<br/>Platform · 6/hf"]:::monolit
    raporlama["raporlama<br/>Platform · 8/hf"]:::monolit
  end
  sepet -->|6| stok
  sepet -->|5| kampanya
  sepet -->|3| katalog
  sepet -->|1| kullanici
  kampanya -->|3| katalog
  katalog -->|2| stok
  katalog -->|1| kampanya
  katalog -->|1| yorum
  arama -->|1| katalog
  odeme -->|2| sepet
  odeme -->|2| kampanya
  odeme -->|1| kullanici
  odeme -->|1| siparis
  siparis -->|3| stok
  siparis -->|2| kargo
  siparis -->|1| bildirim
  siparis -->|1| kullanici
  kargo -->|1| bildirim
  yorum -->|1| kullanici
  yorum -->|1| siparis
  raporlama -->|1| siparis
  raporlama -->|1| odeme
  classDef monolit fill:#eceff1,stroke:#546e7a
  classDef servis fill:#dbeafe,stroke:#1d4ed8
  classDef birlesik fill:#dcfce7,stroke:#15803d
  classDef inceleme fill:#fef3c7,stroke:#b45309,stroke-width:2px
```

