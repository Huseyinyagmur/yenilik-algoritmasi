# Çarşı — modül bağımlılık grafiği

Bu dosya `ruby uygulama.rb grafik` ile üretilir. Kesikli ok (`-.->`) dağıtım birimi sınırını geçen,
yani ağ atlamasına dönüşen çağrıdır; etiket istek başına çağrı sayısıdır. Sarı düğüm: karar modeli
karar vermedi, insan mimar incelemeli.

> Kararlar: Gemini Decision (`gemini-decision-1`), 2026-12-11T09:24:34+03:00. Ana eşik 0,50; düşük eşikler duyarlılık analizidir. Sarı düğümler ana eşikte insan incelemesindedir.

### Önce-A: monolit (1 dağıtım birimi)

```mermaid
flowchart LR
  subgraph monolit_birim["monolit (monolit)"]
    katalog["katalog<br/>Vitrin · 6/hf"]:::monolit
    arama["arama<br/>Vitrin · 9/hf"]:::inceleme
    yorum["yorum<br/>Vitrin · 3/hf"]:::monolit
    sepet["sepet<br/>Sepet-Odeme · 7/hf"]:::inceleme
    odeme["odeme<br/>Sepet-Odeme · 4/hf"]:::inceleme
    kampanya["kampanya<br/>Sepet-Odeme · 12/hf"]:::inceleme
    siparis["siparis<br/>Lojistik · 5/hf"]:::inceleme
    stok["stok<br/>Lojistik · 4/hf"]:::monolit
    kargo["kargo<br/>Lojistik · 3/hf"]:::inceleme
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

### Sonra eşik 0,50 (ana): Gemini Decision + TRIZ (1 dağıtım birimi)

```mermaid
flowchart LR
  subgraph monolit_birim["monolit (monolit)"]
    katalog["katalog<br/>Vitrin · 6/hf"]:::monolit
    arama["arama<br/>Vitrin · 9/hf"]:::inceleme
    yorum["yorum<br/>Vitrin · 3/hf"]:::monolit
    sepet["sepet<br/>Sepet-Odeme · 7/hf"]:::inceleme
    odeme["odeme<br/>Sepet-Odeme · 4/hf"]:::inceleme
    kampanya["kampanya<br/>Sepet-Odeme · 12/hf"]:::inceleme
    siparis["siparis<br/>Lojistik · 5/hf"]:::inceleme
    stok["stok<br/>Lojistik · 4/hf"]:::monolit
    kargo["kargo<br/>Lojistik · 3/hf"]:::inceleme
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

### Sonra eşik 0,40 (duyarlılık): Gemini Decision + TRIZ (3 dağıtım birimi)

```mermaid
flowchart LR
  subgraph monolit_birim["monolit (monolit)"]
    katalog["katalog<br/>Vitrin · 6/hf"]:::monolit
    arama["arama<br/>Vitrin · 9/hf"]:::inceleme
    yorum["yorum<br/>Vitrin · 3/hf"]:::monolit
    kargo["kargo<br/>Lojistik · 3/hf"]:::inceleme
    kullanici["kullanici<br/>Platform · 2/hf"]:::monolit
    bildirim["bildirim<br/>Platform · 6/hf"]:::monolit
    raporlama["raporlama<br/>Platform · 8/hf"]:::monolit
  end
  subgraph sepet_odeme_kampanya_birim["sepet+odeme+kampanya (birlesik)"]
    sepet["sepet<br/>Sepet-Odeme · 7/hf"]:::inceleme
    odeme["odeme<br/>Sepet-Odeme · 4/hf"]:::inceleme
    kampanya["kampanya<br/>Sepet-Odeme · 12/hf"]:::inceleme
  end
  subgraph siparis_stok_birim["siparis+stok (birlesik)"]
    siparis["siparis<br/>Lojistik · 5/hf"]:::inceleme
    stok["stok<br/>Lojistik · 4/hf"]:::birlesik
  end
  sepet -.->|6| stok
  sepet -->|5| kampanya
  sepet -.->|3| katalog
  sepet -.->|1| kullanici
  kampanya -.->|3| katalog
  katalog -.->|2| stok
  katalog -.->|1| kampanya
  katalog -->|1| yorum
  arama -->|1| katalog
  odeme -->|2| sepet
  odeme -->|2| kampanya
  odeme -.->|1| kullanici
  odeme -.->|1| siparis
  siparis -->|3| stok
  siparis -.->|2| kargo
  siparis -.->|1| bildirim
  siparis -.->|1| kullanici
  kargo -->|1| bildirim
  yorum -->|1| kullanici
  yorum -.->|1| siparis
  raporlama -.->|1| siparis
  raporlama -.->|1| odeme
  classDef monolit fill:#eceff1,stroke:#546e7a
  classDef servis fill:#dbeafe,stroke:#1d4ed8
  classDef birlesik fill:#dcfce7,stroke:#15803d
  classDef inceleme fill:#fef3c7,stroke:#b45309,stroke-width:2px
```

### Sonra eşik 0,30 (duyarlılık): Gemini Decision + TRIZ (3 dağıtım birimi)

```mermaid
flowchart LR
  subgraph monolit_birim["monolit (monolit)"]
    katalog["katalog<br/>Vitrin · 6/hf"]:::monolit
    arama["arama<br/>Vitrin · 9/hf"]:::inceleme
    yorum["yorum<br/>Vitrin · 3/hf"]:::monolit
    kargo["kargo<br/>Lojistik · 3/hf"]:::inceleme
    kullanici["kullanici<br/>Platform · 2/hf"]:::monolit
    bildirim["bildirim<br/>Platform · 6/hf"]:::monolit
    raporlama["raporlama<br/>Platform · 8/hf"]:::monolit
  end
  subgraph sepet_odeme_kampanya_birim["sepet+odeme+kampanya (birlesik)"]
    sepet["sepet<br/>Sepet-Odeme · 7/hf"]:::inceleme
    odeme["odeme<br/>Sepet-Odeme · 4/hf"]:::inceleme
    kampanya["kampanya<br/>Sepet-Odeme · 12/hf"]:::inceleme
  end
  subgraph siparis_stok_birim["siparis+stok (birlesik)"]
    siparis["siparis<br/>Lojistik · 5/hf"]:::inceleme
    stok["stok<br/>Lojistik · 4/hf"]:::birlesik
  end
  sepet -.->|6| stok
  sepet -->|5| kampanya
  sepet -.->|3| katalog
  sepet -.->|1| kullanici
  kampanya -.->|3| katalog
  katalog -.->|2| stok
  katalog -.->|1| kampanya
  katalog -->|1| yorum
  arama -->|1| katalog
  odeme -->|2| sepet
  odeme -->|2| kampanya
  odeme -.->|1| kullanici
  odeme -.->|1| siparis
  siparis -->|3| stok
  siparis -.->|2| kargo
  siparis -.->|1| bildirim
  siparis -.->|1| kullanici
  kargo -->|1| bildirim
  yorum -->|1| kullanici
  yorum -.->|1| siparis
  raporlama -.->|1| siparis
  raporlama -.->|1| odeme
  classDef monolit fill:#eceff1,stroke:#546e7a
  classDef servis fill:#dbeafe,stroke:#1d4ed8
  classDef birlesik fill:#dcfce7,stroke:#15803d
  classDef inceleme fill:#fef3c7,stroke:#b45309,stroke-width:2px
```

