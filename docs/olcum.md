
## Ölçüm: Önce-A / Önce-B / Sonra

| Metrik                                           | Önce-A (monolit) | Önce-B (naif mikroservis) | Sonra eşik 0,50 (ana) | Sonra eşik 0,40 (duyarlılık) | Sonra eşik 0,30 (duyarlılık) | Sonra + #10 (eşik 0,40) |
|--------------------------------------------------|------------------|---------------------------|-----------------------|------------------------------|------------------------------|-------------------------|
| Bağımsız dağıtılabilen değişiklik (%)            | 0,0 ± 0,0        | 94,6 ± 1,1                | 0,0 ± 0,0             | 40,1 ± 4,3                   | 40,1 ± 4,3                   | 40,1 ± 4,3              |
| Değişiklik başına yeniden dağıtılan modül (adet) | 12,00 ± 0,00     | 1,09 ± 0,02               | 12,00 ± 0,00          | 5,43 ± 0,18                  | 5,43 ± 0,18                  | 5,43 ± 0,18             |
| Ortalama dağıtım bekleme (sa)                    | 83,0 ± 1,8       | 4,6 ± 1,1                 | 83,0 ± 1,8            | 50,3 ± 2,8                   | 50,3 ± 2,8                   | 50,3 ± 2,8              |
| p50 gecikme (ms)                                 | 7,9 ± 0,1        | 22,4 ± 0,1                | 7,9 ± 0,1             | 19,0 ± 0,1                   | 19,0 ± 0,1                   | 19,0 ± 0,1              |
| p95 gecikme (ms)                                 | 39,5 ± 0,3       | 127,2 ± 2,0               | 39,5 ± 0,3            | 94,1 ± 0,3                   | 94,1 ± 0,3                   | 62,2 ± 0,7              |
| İstek başına ağ atlaması (adet)                  | 0,00 ± 0,00      | 6,54 ± 0,03               | 0,00 ± 0,00           | 4,46 ± 0,01                  | 4,46 ± 0,01                  | 2,76 ± 0,01             |
| Dağıtım birimi (adet)                            | 1 ± 0            | 12 ± 0                    | 1 ± 0                 | 3 ± 0                        | 3 ± 0                        | 3 ± 0                   |
| İşletim maliyeti (₺/ay)                          | 46.800 ± 0       | 231.600 ± 0               | 46.800 ± 0            | 80.400 ± 0                   | 80.400 ± 0                   | 80.400 ± 0              |
| Gemini Decision karar süresi (ms, ort. / maks.)  | —                | —                         | 588 / 707             | 588 / 707                    | 588 / 707                    | 588 / 707               |

- Karar modeli: Gemini Decision (Google Gemini Decisions API), model `gemini-decision-1`, kararların tarihi 2026-12-11T09:24:34+03:00
- Sonra eşik 0,50 (ana): önceden belirlenmiş ana sonuç. Diğer Sonra sütunları aynı kararlarla, modele yeniden sorulmadan, sonuç görüldükten sonra yapılan duyarlılık analizidir.
- Sonra + #10 (eşik 0,40): sonuçlar görüldükten sonra eklenen ikinci TRIZ müdahalesi (#10 Ön eylem). Aynı kararlar ve tohumlar; ekip sınırını geçen, istek başına ≥ 3 çağrılı ve birim sınırını aşan kenarlar tek toplu ön-yükleme çağrısına iner (1 atlama + öğe başına 0,2 ms yük). Toplu kenarlar: sepet → stok (6), sepet → katalog (3), kampanya → katalog (3)
- Koşu: 5 tohum (1301, 1302, 1303, 1304, 1305), koşu başına 10000 istek + 4 haftalık değişiklik akışı; ortalama ± örneklem std
- Ortam: ruby 3.4.11 (2026-09-23 revision 592f1ffdb3) +PRISM [x64-mingw-ucrt]; 20 çekirdek
- Sonra eşik 0,50 (ana) topolojisi: monolit (katalog, arama, yorum, sepet, odeme, kampanya, siparis, stok, kargo, kullanici, bildirim, raporlama)
- Sonra eşik 0,40 (duyarlılık) topolojisi: monolit (katalog, arama, yorum, kargo, kullanici, bildirim, raporlama) · sepet+odeme+kampanya (sepet, odeme, kampanya) · siparis+stok (siparis, stok)
- Sonra eşik 0,30 (duyarlılık) topolojisi: monolit (katalog, arama, yorum, kargo, kullanici, bildirim, raporlama) · sepet+odeme+kampanya (sepet, odeme, kampanya) · siparis+stok (siparis, stok)

### Eşik başına dağıtım birimi

| Modül     | Model kararı         | Sonra eşik 0,50 (ana) | Sonra eşik 0,40 (duyarlılık) | Sonra eşik 0,30 (duyarlılık) |
|-----------|----------------------|-----------------------|------------------------------|------------------------------|
| katalog   | modülde kalsın (%57) | monolit               | monolit                      | monolit                      |
| arama     | modülde kalsın (%42) | monolit               | monolit                      | monolit                      |
| yorum     | modülde kalsın (%56) | monolit               | monolit                      | monolit                      |
| sepet     | birleştir (%47)      | monolit               | sepet+odeme+kampanya         | sepet+odeme+kampanya         |
| odeme     | birleştir (%45)      | monolit               | sepet+odeme+kampanya         | sepet+odeme+kampanya         |
| kampanya  | birleştir (%43)      | monolit               | sepet+odeme+kampanya         | sepet+odeme+kampanya         |
| siparis   | birleştir (%49)      | monolit               | siparis+stok                 | siparis+stok                 |
| stok      | modülde kalsın (%55) | monolit               | siparis+stok                 | siparis+stok                 |
| kargo     | modülde kalsın (%47) | monolit               | monolit                      | monolit                      |
| kullanici | modülde kalsın (%77) | monolit               | monolit                      | monolit                      |
| bildirim  | modülde kalsın (%82) | monolit               | monolit                      | monolit                      |
| raporlama | modülde kalsın (%72) | monolit               | monolit                      | monolit                      |

### Modül bazlı karar raporu (Sonra eşik 0,50 (ana))

| Modül     | Ekip        | Değ./hf | Gemini Decision kararı | Dağıtım birimi | ms  | Not                                                                |
|-----------|-------------|---------|------------------------|----------------|-----|--------------------------------------------------------------------|
| katalog   | Vitrin      | 6       | modülde kalsın (%57)   | monolit        | 707 |                                                                    |
| arama     | Vitrin      | 9       | modülde kalsın (%42)   | monolit        | 668 | ⚠ Gemini Decision emin değil (düşük güven), insan mimar incelemeli |
| yorum     | Vitrin      | 3       | modülde kalsın (%56)   | monolit        | 489 |                                                                    |
| sepet     | Sepet-Odeme | 7       | birleştir (%47)        | monolit        | 556 | ⚠ Gemini Decision emin değil (düşük güven), insan mimar incelemeli |
| odeme     | Sepet-Odeme | 4       | birleştir (%45)        | monolit        | 633 | ⚠ Gemini Decision emin değil (düşük güven), insan mimar incelemeli |
| kampanya  | Sepet-Odeme | 12      | birleştir (%43)        | monolit        | 598 | ⚠ Gemini Decision emin değil (düşük güven), insan mimar incelemeli |
| siparis   | Lojistik    | 5       | birleştir (%49)        | monolit        | 557 | ⚠ Gemini Decision emin değil (düşük güven), insan mimar incelemeli |
| stok      | Lojistik    | 4       | modülde kalsın (%55)   | monolit        | 569 |                                                                    |
| kargo     | Lojistik    | 3       | modülde kalsın (%47)   | monolit        | 568 | ⚠ Gemini Decision emin değil (düşük güven), insan mimar incelemeli |
| kullanici | Platform    | 2       | modülde kalsın (%77)   | monolit        | 602 |                                                                    |
| bildirim  | Platform    | 6       | modülde kalsın (%82)   | monolit        | 570 |                                                                    |
| raporlama | Platform    | 8       | modülde kalsın (%72)   | monolit        | 540 |                                                                    |
