# Drömmer <VERSION>

Första versionen av Drömmer, en Mac-app för föredrag: bygg dem, repetera dem och håll dem, ensam eller med en
AI-agent vid din sida. Den fjärde appen i Brattoo-serien, bredvid Glimmer, Flimmer och Jämmer. Fri och öppen källkod
(MIT). Kräver macOS 27 eller senare på Apple silicon.

## Vad den gör

- **Föredrag med slides och subslides.** En slidelista med subslides som du visar eller hoppar över, en duk, en
  inspektör, bilder, filmer, webbsidor, QR-koder och omröstningar, sex rörliga bakgrunder och övergångar från
  Drömljus till Partikelvirvel, var och en provad på plats innan du presenterar. Ett slidebibliotek sparar slides att
  använda i andra föredrag, och en översikt visar hela berättelsen stort, för att ordna den. Släpp flera bilder på en
  slide så blir resten dess subslides.
- **Presentera på en andra skärm.** Scenen på sin egen skärm (eller i ett fönster, för att repetera),
  talarfönstret med sliden, nästa, dina anteckningar, tiden (den startar med föredraget) och klockan; varje steg ett
  val bort; tangenter och klickers; håll och svart. Visa tiden för publiken, lugna scenens rörelse eller börja om
  repetitionen utan att lämna den; en film visar var den är och hur mycket som är kvar, och en introfilm går vidare av
  sig själv. Macens skärm somnar inte medan du presenterar, och om projektorns sladd åker ur kliver scenen åt sidan så
  att du behåller dina anteckningar, och kommer tillbaka när den är tillbaka. Om Macen startar om mitt i föredraget
  tar Fortsätt föredraget vid där du var.
- **Lyssnar medan du talar.** Macen transkriberar (Apples tal på enheten, eller Jämmer för svenska); med förslag
  föreslås nästa steg och du bekräftar; stora liveinsikter med dina egna ord på scenen, och privat stöd som bara du
  ser.
- **Publiken är med från sina telefoner**, genom en relä du själv kör: telefonen som fjärrkontroll, omröstningar med
  resultat direkt och frågor via SMS, som visas på scenen med ett kort AI-svar. Inställningar › Relä testar ditt relä
  och säger rakt ut vad som fungerar; manualen går igenom hur du ställer in ett, och en agent som du kör kan göra det
  med dig.
- **En redigeringschatt och AI-hjälp.** Bygg eller ändra ett föredrag genom att be om det (varje svar är ett
  ångrasteg), förslag ur ditt bibliotek och ditt eget LinkedIn-arkiv, översättning, bildbeskrivningar och Generera
  bild. Text går till den tjänst du väljer (OpenRouter, OpenAI, Anthropic, xAI, Google Gemini, Berget eller Grunden),
  bilder till OpenRouter, OpenAI, Google Gemini, fal eller Hedra, alla med din egen nyckel.
- **Agenter kan styra den** genom ett lokalt API på 127.0.0.1 (guiden finns i appen); det startar aldrig mikrofonen
  och öppnar aldrig scenen. **Fungerar med Glimmer och Jämmer**: redigera en bild i Glimmer, få en films textning
  från Jämmer.
- **Ett utskick** till publiken som webbsida eller PDF, och import av föredrag från presenter-2.

## Bra att veta

- Dina nycklar ligger i nyckelringen och skickas bara till den tjänst de hör till. Betalda steg frågar först, varje
  gång, med priset eller med ett tydligt "priset är inte känt i förväg".
- Det som lämnar Macen sägs innan det lämnar den, en gång per tjänst: text till den AI-tjänst du valt, aldrig ljud.
- Andra tjänster än OpenRouter är byggda efter sin dokumentation och säger det i Inställningar tills ett riktigt
  anrop från Drömmer har fungerat.
- Lokala modeller i Ollama erbjuds först när en klarar Drömmers eget prov på svenska och med verktyg; ingen har gjort
  det än.
- Engelska och svenska; Drömmer följer Macens språk. Alla fönster är mörka, hur Macen än är inställd.
