# COMFORT.md rad 1–77 för Drömmer

Genomgång 2026-11-25 av koden, med det som GUI-proven i fas 1–5 har visat. Läge: **ok** (redan bra), **rättat** (med
commit), **fel** (finns kvar, åtgärd nämnd), **–** (mönstret gäller inte Drömmer), **?** (inte kontrollerat i appen än:
kräver ett GUI-prov, och står inte som ok förrän det är gjort).

| # | Mönster (kort) | Drömmer |
|---|---|---|
| 1 | Pekaren visar vad ett tryck gör | – (inga handtag eller zoner; listor och knappar) |
| 2 | Handtag syns och går att träffa | – |
| 3 | Osynliga zoner | – |
| 4 | Kontextmenyer ur registret | ok (slidelistans kontextmeny och menyraden byggs ur `Operations.commands`) |
| 5 | ⌘K når alla kommandon | rättat 633c20c: View › Command Palette… (⌘K) läser menyraden, så den når allt med menyernas egen validering, skäl och kortkommando |
| 6 | Avstängt kommando säger varför | ok (`TalkDocument.availability` ger skälet; menyns hjälptext; frågas igen vid körning) |
| 7 | Varje väntan kan stoppas | rättat (Stopp i sidfoten för Generate Image, Describe och Translate; stoppar bara det fönstrets AI-steg, med en vanlig Task så att avbrottet når URLSession; ett stoppat betalt anrop säger att det kan ha debiterats och resultatet används inte) |
| 8 | Skriven text går aldrig förlorad | ok för chatten (meddelandet står kvar utan nyckel, fas 4-provet) och fälten (utkast committas när fältet lämnas); repetitionsraden byggd 2026-11-27: en rad som inte togs emot står kvar i fältet (GUI ?) |
| 9 | Ett reglagedrag är ett ångrasteg | ok (styrkereglaget committar när draget slutar) |
| 10 | Avbruten dialog lämnar inga steg | ok (Generate Image och de betalda frågorna gör inget vid Avbryt) |
| 11 | Visningsläge är aldrig ett ångrasteg | ok (Inspector, Library) |
| 12 | Upprepade piltangenter är ett steg | ok (GUI 2026-11-25: två Flytta ned, ett Ångra tar tillbaka en flytt; ett steg per tryck) |
| 13 | Sena resultat blir egna steg | ok (API, chatten, översättning, bild: `separateStep`) |
| 14 | Kortkommandon krockar inte, med test | ok (`reservedShortcuts` och testet i DrommerAgentTests) |
| 15 | Ett verktyg tar inte ett annats | – |
| 16 | Spara och Exportera föreslår namn och ändelse | ok (utdelningen: föredragets titel och .pdf/.html, nu genom `SafeName`, 2a3668e) |
| 17 | Sifferfält tar inskrivning; reglage har värdefält | rättat (styrkereglaget har ett fält som tar inskrivning och ↑↓, `CommitNumber`) |
| 18 | Värden visas medan man drar | ok (styrkan i procent) |
| 19 | Sökning förlåter stavfel och accenter | ok (`Search` viker accenter och bredd, tål ett stavfel) |
| 20 | Svenska läcker inte ut | ok (katalogkontroll; repetitionsorden rättade i fas 3) |
| 21 | Hovring och pekande hand | ok (GUI ok, Anders 2026-11-28: chips, slidelistan och knapparna lyser under pekaren, pekaren är en pil) |
| 22 | Dra och släpp, filer var som helst | ok (filer på listan blir slides, på duken blir slidens bild); byggt 2026-11-28: filer var som helst annars i fönstret (inspektören, chatten, marginalerna) blir slides som på listan GUI ok, Anders 2026-11-28: en bild på inspektören eller marginalen blev en ny slide. |
| 23 | Fokus hoppar inte och syns | ok (GUI ok, Anders 2026-11-28: fokusringen syns och flyttar ett steg i taget med Tab) |
| 24 | Reducera rörelse | ok (övergångar, terminalintro, påskägg, insikter; render-testet) |
| 25 | Paneler från menyraden | ok (View › Show Inspector, Window › Slide Library) |
| 26 | Delete gör det man väntar sig | ok i slidelistan (`onDeleteCommand`); biblioteket byggt 2026-11-27: Delete frågar som snabbmenyn, Avbryt är standard (GUI ?) |
| 27 | Dialoger minns värden; första fältet har fokus | ok (GUI: Inställningar för föredraget öppnar med markören i första fältet; bildprompten likaså, d90c8d6) |
| 28 | Nivåmätare där ljud blandas | – (inget ljud blandas); mikrofonens nivå visas i Lyssna medan den lyssnar, byggd 2026-11-27 (GUI ? kräver mikrofonen: Anders runda) |
| 29 | Styrplattan | – |
| 30 | Namngivna, översatta ångrasteg | ok (alla operationer och kommandon har namn; check-strings fäller ett namnlöst, af5c3f5) |
| 31 | Egen ångrastack i fönstrets UndoManager | ok (en enda UndoManager per dokument) |
| 32 | Åtgärd på flera markerade är ett steg | ok (radera, duplicera, flytta, släpp av flera filer) |
| 33 | Klipp ut, Kopiera, Klistra in | ok för slides (egen pastebordstyp); rättat 633c20c: tom yta i slidelistan har Klistra in här och Lägg till slide |
| 34 | Listor med tangentbordet; Quick Look | byggt 2026-11-27: mellanslag visar slidens bild eller film i Quick Look, i slidelistan och i biblioteket; utan bild ett pip () GUI ok, Anders 2026-11-28 (Quick Look på mellanslag). |
| 35 | Piltangenter knuffar objekt | – (ingen fri yta) |
| 36 | Lägets kommandon i menyraden | rättat (Spela upp-menyn har Nästa steg, Föregående steg, Håll, Svart scen, Tid, Film och Lyssna under presentationen; påskägget är bara tangenten 1, avsiktligt dolt) |
| 37 | En kontextmeny per objekt | ok |
| 38 | Klick markerar, dubbelklick öppnar | ok (GUI ok, Anders 2026-11-28: i slidelistan och biblioteket) |
| 39 | Samma operation samma väg | ok (allt går genom `TalkEdit` och `TalkDocument.apply`) |
| 40 | Zoom och ⌘F i vyn framme | – (ingen text att söka i fönstret; bibliotekets sökfält) |
| 41 | Esc avbryter gester | ok (GUI ok, Anders 2026-11-28: Esc mitt i en dragning i listan lämnar sliden där den var; omordning och ⌘Z i ett steg) |
| 42 | Esc stänger varje ark | rättat (Talk Settings stängdes inte med Esc; nu gör det det; de andra arken hade redan Esc) |
| 43 | Esc i ett fält släpper utkastet | ok (`CommitField` `onExitCommand`) |
| 44 | Fönstrets tangenter tar inte fokuserad kontrolls | ok (presentationens tangenter lämnar ett redigerbart textfält) |
| 45 | Pekaren fastnar aldrig | – (inga egna pekare; scenen döljer pekaren tills musen rör sig) |
| 46 | Lagerritade knappar | – |
| 47 | Läsläge och lås syns | – |
| 48 | Förbudspekare vid otillåtet släpp | ok (GUI ok, Anders 2026-11-28: en .zip på duken visar förbudspekaren och ändrar inget) |
| 49 | Laddar, tomt och fel är tre lägen | ok (Anslut mobil: ansluter, fel, klar; biblioteket: tomt, ingen träff, fel att läsa och fel att radera, och laddar finns inte: det läses vid start) |
| 50 | Ett fel har en väg vidare | byggt 2026-11-28: Anslut mobil har Försök igen; ett AI-steg som misslyckas (Generera bild, Beskriv, Översätt) har Försök igen i statusraden (ett betalt frågar igen), en saknad nyckel Öppna Inställningar; chatten har Försök igen (meddelandet står kvar i fältet) eller Öppna Inställningar; förslagen Öppna Inställningar vid saknad nyckel (annars är Föreslå knappen bredvid); ett oläsligt bibliotek visar sin mapp GUI ok, Anders 2026-11-28 (utan nätverk: Försök igen). |
| 51 | Obestämt förlopp står aldrig på 0 % | ok (parkoppling obestämd; undertexter med andel) |
| 52 | Nätknapp visar väntan inom 100 ms, inget andra klick | ok (Open Voting, Suggest, chatten stängs av medan de väntar) |
| 53 | Ändringar mot servern i ordning | ok (mobilens kommandon ett i taget med kvittens) |
| 54 | Vägrad ändring backar med besked | ok (mobilens kvittens bär felet) |
| 55 | Kvitton lika överallt och försvinner | rättat (kvitton i sidfoten försvinner efter sex sekunder om inget annat sagts; fel står kvar; Kopierad i två sekunder överallt) |
| 56 | Ändring utom synhåll ger notis med vägen | byggt 2026-11-27 (GUI ?): Redigera i Glimmer säger att versionen kom tillbaka; en agents ändring i ett föredrag utom synhåll (minimerat, flik bakom, dolt) sägs i det föredragsfönster som syns, med Visa; Spara i biblioteket och en agents ändring av biblioteket (spara, ta bort, lägga tillbaka) säger det med Visa biblioteket; en sparad handout har Visa i Finder |
| 57 | Osparade formulär överlever flikbyte | ok (GUI: det som skrivits i rubrikfältet finns kvar efter byte till Anteckningar och tillbaka) |
| 58 | Fält användaren skrivit fylls aldrig tyst | ok (översättning skriver bara översättningen, aldrig grundfälten) |
| 59 | Det man betalat för ligger kvar | rättat: en genererad bild ligger kvar i föredragets media (paid) och en AI-beskrivning på sin bild (aiDescription) när steget ångras eller jobbet stoppas; ångra tar bort den från sliden, aldrig ur föredraget (PaidResults, test) |
| 60 | Return väljer aldrig det som kostar | ok (PaidAsk: Avbryt är förval, Return betalar aldrig; fas 4-provet) |
| 61 | Innehåll som visas en gång | ok (mobillänken går att kopiera och göra om; inget visas bara en gång) |
| 62 | Panel via kortkommando sätter markören i fältet | rättat dca7f93: Slidebiblioteket öppnar med markören i sökfältet (GUI-provet såg fokus i listan) |
| 63 | Samma tangent ny rad och skicka | ok: chattens fält är samma slags fält som Glimmers assistent (Return skickar, systemets radbrytningstangent ger ny rad); Glimmer har dessutom ⌘Return på Skicka, som i Drömmer redan är omnibarens (fråga assistenten) |
| 64 | Autokomplettering | – |
| 65 | Reglage återställs med dubbelklick eller ⌥-klick | rättat (styrkereglaget, som ett namngivet steg) |
| 66 | Mellanslag spelar i varje spelare | – (mellanslag är Nästa under presentationen, K spelar filmen; Studion spelar inte film) |
| 67 | Lokala lägen syns och kan nollställas | ok (Tillåt agentstyrning är av vid varje start; prisbockarna syns i Inställningar) |
| 68 | Inställningar landar på rätt flik | rättat (saknat relä eller SMS-brygga landar på Mobil, saknad nyckel på AI-tjänster; menyn behåller senaste fliken) |
| 69 | Bilder som inte laddar har feltillstånd | ok (scenen visar en bildsymbol för saknad bild och en filmsymbol för saknad film; saknade media räknas i förkontrollen; en webbsida som inte laddar visar sin adress med en jordglob i stället för en vit sida, 2026-11-27) GUI ok, Anders 2026-11-28 (webbsidan som inte laddar: adressen med en jordglob). |
| 70 | Sparpaneler som ark, egen mapp per export | ok (webb och PDF minns var sin mapp) |
| 71 | Öppningspanel och släpp från Finder | ok (bilder och filmer går att släppa på duken och listan) |
| 72 | Radering frågar lika; små raderingar ångras | ok (slides raderas utan fråga och ångras) |
| 73 | Kopiera-knapp för adresser | ok: agentraden i startrutan och Help › Agent Access (Kopiera ⇧⌘C, "Kopierat" i 2 s, som syskonen), Help › Agent Guide öppnar /drommer; mobillänken |
| 74 | Autoscroll vid dra mot kanten | ok (GUI ok, Anders 2026-11-28: listan rullar själv när en slide dras mot nederkanten, 35 slides) |
| 75 | Små objekt ger handtagen plats | – |
| 76 | Haptik vid snäpp | – |
| 77 | Sent resultat tar inte markeringen | ok (analysresultat från en äldre epok släpps; bild och översättning ändrar inte markeringen) |
| 78 | Menyhänvisningar i texter finns i menyn, på alla språk | ok: MenuPathTests läser menyerna ur MainMenu, registret och inställningsflikarna och prövar varje "Meny › Post" i katalogen (en, sv), manualen, FAQ:n och guiden, med en tredje nivå mot katalogens titlar; den hittade guidens "Settings › Speech › Download" (knappen heter Download Apple's … Speech Model) |
| 79 | Ingen tråd i en pool väntar på arbete i samma pool; testkörningen har en vakthund | ok: ingen semafor, wait eller sync i GCD:s globala köer eller Swifts pool (sökt i App/, paketets källor och tester: DispatchSemaphore, DispatchGroup, .wait, .sync, NSCondition, Thread.sleep, waitUntilExit); den enda semaforen (handoutens filmstillbild, LibraryController.still) väntar på huvudtråden, högst 5 s, på AVFoundations egen kö; PerfTests sover på huvudtråden medan kopian går i en Task.detached. scripts/swift-test.sh stoppar körningen efter DROMMER_TEST_LIMIT (20 min) och namnger testen som startade men aldrig slutade; test.sh, test-changed.sh och perf.sh går genom den |
| 80 | Bildarbete utanför huvudtråden i en autoreleasepool per jobb | inget hittat (mätt 2026-12-01, PoolMemoryTests, DROMMER_POOL_PROBE=1): tio avkodningar av en 6000 × 4000-bild för scenen i Task.detached (39 MB var avkodad) +0,8–2,5 MB, med egen pool +0,5–1,3; NSImage(data:) som syskonversionen prövar +0–1,7; den lilla JPEG:en till en tjänst +1,1–1,4; filmens blixtkontroll över 1800 bildrutor +0–0,6. Inget samlas, så inga pooler och ingen källregel; handoutens bilder görs på huvudtråden, vars körslinga tömmer poolen |
| 81 | En nyckel som sparas eller tas bort i Inställningar når ett öppet föredrag direkt (Flimmers fel 2026-12-01) | fanns: chattens rad (tjänst · modell, eller Ingen nyckel) och raderna om att en nyckel behövs (statusraden efter Generate Image/Beskriv/Översätt, chattens, bibliotekets förslag) läste nyckeln när de ritades och ändrades först när något annat ritade om dem. Rättat: AIWatch säger till vid varje sparad eller borttagen nyckel och vald tjänst eller modell; raderna ritas om och "behöver en nyckel" försvinner när nyckeln finns. Generate Image har ingen modellmeny eller prisrad i fönstret: tjänst, modell och prisfrågan tas vid klicket. scripts/e2e-keys.sh prövar det med låtsasnycklar i minnet (-DrommerTestPaidStub, bara "stub-" tas emot, inget lämnar datorn) |
| 82 | Beskriv med AI följer den valda texttjänsten (Glimmers läsning av syskonen 2026-12-01) | fanns: fönstret och agentens image-description gick alltid till OpenRouter med OpenRouter-nyckeln. Rättat: texttjänstens modell som ser bilder (Provider.visionModel, läst i tjänsternas egna dokument 2026-12-01; alla sju texttjänster har en), bilden i varje adapters dokumenterade form som JPEG på högst 1568 px; nyckelraden och prisfrågan namnger tjänsten, och priskryssen gäller per tjänst. En tjänst utan sådan modell säger "kan inte beskriva bilder; välj …" i fönstret och 422 cant_describe för agenten, före nyckel och pris. ProviderTests och RouterTests |

Rättat i denna genomgång: 42 och 68 (2b40430). Rättat efteråt: 36, 7, 55, 17, 65, 5 (⌘K) och 33 (Klistra in här),
båda i 633c20c. Inga rader står kvar som fel.

Efter genomgången (fas 7, 2026-11-25), det som tillkommit:
- Startrutan för agenter: Stäng är standardknapp, Esc stänger, Kopiera ⇧⌘C med kvitto i 2 s, "Visa vid start" går att stänga av (som syskonen).
- ⌘K: Esc stänger, Retur kör, ett klick utanför stänger; ett kommando som inte kan köras säger varför.
- Fortsätt föredraget: ett eget fönster i stället för en appmodal fråga, så menyerna (Avsluta, Hjälp) fungerar medan den står öppen; Retur fortsätter, ingen Esc (den skulle behöva välja).
- Jobb som agenter startar (PDF, textning, bilder) syns i varje föredragsfönsters statusrad med Stoppa.
- Rad 59 rättad, för fönstret och för agentens generate_image och describe_image.

Prövade i GUI 2026-11-25: 12, 27, 57 ok; 62 rättad. Anders samlade runda 2026-11-28: 21, 23, 38, 41, 48, 74 ok, och de byggda 22, 34, 50, 69 ok; två fel rättade i rundan (Esc avslutar presentationen och talarfönstret hamnar aldrig under scenen, 3093b9d i den nya historiken; inspektörens knappar och etiketter, ee8eca0). Kvar att se: 8 (repetitionsraden), 26 (Delete i biblioteket), 28 (mikrofonens nivå), 56 (Visa vid en agents ändring utom synhåll). Byggt 2026-11-27 och prövas där (tangenter och mikrofon, som ett skript inte trycker): 8, 26, 28, 34 och 69:s webbsida.
