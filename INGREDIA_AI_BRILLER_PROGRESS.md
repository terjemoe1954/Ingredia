# Ingredia – AI-briller: fremdrift

Oppdatert 14. desember 2026. Arbeidsordre: `INGREDIA_AI_BRILLER_MILESTONES.md`.
Personlig pilot **1.4.1 (9) er lastet opp til intern TestFlight** etter brukerens autorisasjon. Apple bekrefter Upload succeeded. Ferdig prosessering og manuell tilordning til gruppen med bare Terje er ikke bekreftet. Ingen offentlig App Store-utgivelse eller fysisk enhetstest utført. Se siste logg.

## Status

| Milepæl | Status | Faktisk resultat |
| --- | --- | --- |
| M0 | delvis | Prosjekt og kodeflyt kartlagt. Bygg og tester kjører nå. Ingen urørt kamerabaseline eller fysisk skanning er utført. |
| M1 | delvis | Intern konfigurasjon, Smartbriller-meny og isolert syntetisk resultatflyt implementert og UI-verifisert. 122/122 interne tester bestått. Fysisk iPhone-regresjon og kobling til virkelig aktiv profil ved ekte brilleskanning gjenstår. |
| M2 | delvis | EAN-13/EAN-8/UPC-A/UPC-E, rotasjon, to koder, syntetisk demping/skjuling og kontrollsiffer er testet med Vision. Live-rammebehandling med to treff, 5 Hz, frist og gamle svar er implementert/testet. Faktisk kamerastream/frakobling/forgrunn integreres i M3 og må testes med kilde. |
| M3 | delvis | DAT 1.1.1 eksakt resolvert i separat internt target. 157/157 tester bestått: mock-stream/resultat, avslag, stopp, strømbrudd, timeout og reconnect. Meta UI og ordinær skannerreserve verifisert i simulator; ordinær Release uten Meta/testdata/tillatelser bestått. Ekte profil/produktflyt og fysisk signering/registrering gjenstår. |
| M4 | delvis | Felles resultattekst på bokmål/engelsk/thai, AVSpeechSynthesizer, eksplisitt faktisk lydrute og stopp/én opplesing implementert. 174/174 interne tester og taleknapper i simulator bestått. Fysisk lyd/stemmer, thai-gransking og faktiske briller gjenstår. |
| M5 | delvis | 174/174 interne tester, Meta-/pilot-UI og ordinær skannerreserve bestått i simulator. Ny ordinær Release uten Meta/tale/testtyper eller nye tillatelser bestått. Pilotarkiv uten mock/testvideo kontrollert. Fysisk testmatrise gjenstår. |
| M6 | blokkert | Krever fysisk testing med Terjes iPhone 15 Pro og bekreftet brillemodell/tilgang. Telefonen er synlig i Xcode, men er ikke brukt. |
| M7 | delvis | Denne loggen beskriver faktisk tilstand og videre arbeid. Ingen ferdig brilleleveranse. |

## M0: faktisk prosjekt og utgangspunkt

- Arbeidsmappe fra `pwd`: `/Users/terjemoe/Desktop/My Apps/Ingredia`.
- Faktisk prosjekt: `Ingredia.xcodeproj`, scheme `Ingredia`.
- `xcodebuild -version`: Xcode 27.2, build 27B52.
- Valgt via Xcode: `iPhone 17`, iOS 27.2, arm64 simulator.
- Xcode viser også fysisk `iPhone 15 Pro`, iOS 27.2.1. Ikke installert eller kjørt på den.
- Faktisk deployment target i prosjektet er 26.5 (eldre kontekst sier 17+). Ikke endret.
- App-ID `com.terjemoe.Ingredia`, versjon 1.4, build 8 er beholdt.
- Ingen `AGENTS.md` funnet i repoets filoversikt eller søket under Desktop. Lest milepælplanen, `NEXT_SESSION.md` og `Extra/CODEX_CONTEXT.md`.
- Branch ved start: `main`. `git switch -c feature/ingredia-meta-glasses` feilet: `cannot lock ref ... unable to create directory for .git/refs/heads/feature/ingredia-meta-glasses`. Ingen Git-opprydding eller overskriving utført.
- `git status --short` viste allerede endringer i prosjektfil, modeller, språk, oppslag, cache, allergenvurdering, resultatvisning, innstillinger og tester; samt nye Kassalapp-filer og milepælplanen. Disse er bevart.

### Reell kodeflyt

1. `Scanner/BarcodeScannerView.swift` bruker AVFoundation med EAN-8, EAN-13, UPC-E og Code 128. Første metadataobjekt med tekst leveres én gang gjennom `onCode`; sesjonen stoppes.
2. `Views/HomeView.swift` lukker skanneren og kaller `lookup(code:)`. Manuell inntasting og retry bruker samme metode. Etter denne endringen kaller den `ScanProductLookup.product(for:)`, som videresender uendret tekst til eksisterende aggregator.
3. `ProductLookupAggregator` bruker som standard Open Food Facts. Provider-data flettes og blir `ScannedProduct`. Injiserbare providere muliggjør tester uten nett.
4. HomeView oppdaterer/innsetter SwiftData-produkt etter returnert strekkode og åpner `ProductResultView`. Oppslagsfeil vises med retry. Det finnes ikke en egen cache-fallback i denne HomeView-metoden; tidligere produkter kan åpnes fra lokal historikk.
5. Aktiv profil kommer fra `UserProfile.activeProfile`. `SafetyAnalyzer` vurderer ingredienser, allergentagger og spor mot profilen. `AlternativeRankingService.assessment` brukes i resultatvisningen.
6. `ProductResultView` henter alternativer separat gjennom `AlternativeProductService`, lokal produkthistorikk og `AlternativeProductCacheStore`; nye alternativer kan skrives til cache. Derfor må intern testvisning isoleres også fra denne flyten før den tas i bruk.
7. Språk styres av `AppLanguage`/`AppText` (bokmål, engelsk og thai). RootView/SettingsView og SwiftData-profilene er ikke endret.

Ulike alternativer ved gjentatt skanning: **ikke reprodusert/testet**, fordi simulatoren ikke startet. Alternativmotoren er ikke endret i denne oppgaven.

## Faktiske kontroller

| Kontroll | Resultat |
| --- | --- |
| `xcrun simctl list devices` | Feilet med CoreSimulatorService connection invalid / connection refused; simdiskimaged svarte ikke. |
| `xcodebuild -list -project Ingredia.xcodeproj` | Startet, men ga ikke et fullført resultat under den opprinnelige samlede verktøykjøringen. Xcodes enhetsliste bekreftet aktivt scheme Ingredia og tilgjengelige simulatorer. |
| Xcode `XcodeListRunDestinations` og `XcodeSwitchRunDestination(iPhone 17)` | Bestått: simulatoren er valgbar i Xcode. |
| Xcode `BuildProject` før kodeendring | Bestått, 10,448 s, ingen feil. Logg `BuildProject-Log-20261214-052510.txt`. |
| Xcode `RunAllTests` før kodeendring | Startet; ingen ferdig testoppsummering mottatt. Den ventende verktøykjøringen ble avsluttet uten resultat. Ingen testantall eller bestått-status kan oppgis. |
| Device-interaction: workspace-session, InstallAndRun, Synthesize | Blokkert. InstallAndRun: `The device simulator cannot be connected`. Synthesize: `The task timed out. Please try again.` Ingen skjermbilder/hierarki. Økten avsluttet. |
| Xcode `XcodeRefreshCodeIssuesInFile` på dekoder og nye tester | Ingen diagnostikk. Dette er ikke testutførelse. |
| Xcode `BuildProject(buildForTesting: true)` etter første kodeendringer | Bestått, 34,689 s, ingen feil. Logg `BuildProject-Log-20261214-052908.txt`. |
| Xcode `BuildProject(buildForTesting: true)` etter endelige regresjonstester | Bestått, 8,12 s, ingen feil. Logg `BuildProject-Log-20261214-053035.txt`. |
| Vanlig iPhone-skanning før og etter | Forsøkt UI-kontroll, men blokkert av simulatorforbindelsen. Fysisk kameraavlesning ikke utført. |

Bygglogger ligger under Xcodes ActionArtifacts-mappe i `/var/folders/rp/vbfp_nzd5813pg8njfphr05w0000gn/T/ActionArtifacts/1D1CBE07-499C-4B5F-8112-B4EE3E8494DF/BuildProject/`. UI-installasjonen overlappet kodearbeidet; ingen urørt UI-baseline ble observert. Ny testutførelse etter endringene er ikke kjørt fordi simulatorforbindelsen feilet. Testmålet er bygget etter siste endring.

## Endringer i denne arbeidsøkten

- `Ingredia/Services/ScanProductLookup.swift`: lite felles inngangspunkt til eksisterende aggregator; ingen egen database, normalisering eller lagring.
- `Ingredia/Views/HomeView.swift`: én oppslagslinje bruker det felles inngangspunktet. Kamerakode, lagring og visning er ellers beholdt.
- `Ingredia/Scanner/BarcodeImageDecoder.swift`: Vision-analyse på en actor, eksplisitt orientering, EAN-13/EAN-8/UPC-E, kontrollsiffer og UPC-E-ekspansjon. Avviser manglende kode og flere ulike payloads. Beholder original payload til provider; UPC-A/EAN-identitetsregler er ennå ikke fullført.
- `IngrediaTests/BarcodeImageTests.swift`: egne syntetiske EAN-13-bilder generert i minnet; fire orienteringer, tomt bilde, gyldige/ugyldige kontrollsiffer og UPC-E. Regresjonstest sammenligner produkt/allergenvurdering fra bilde og telefonkode med injisert syntetisk provider og melkeprofil. Test for innledende null. Ingen nett, lagring eller ekte profil.
- `INGREDIA_AI_BRILLER_PROGRESS.md`: denne loggen.

Testbilder er foreløpig testkode som genererer PNG i minnet, ikke en meny i appen. Ingen bildeopplasting eller kameraramme-logging innført.

## Neste arbeid før fysisk test – opprinnelig liste fra første økt

1. Få simulatoren koblet til igjen i Xcode. Kjør referansetester og vanlig skanner/manuell reserveinngang, deretter de nye testene. Behold skillet mellom kompilering og faktisk utførelse. Bekreft også test på telefonkamera før og etter videre endringer når fysisk test tas opp.
2. Fullfør M1 med intern konfigurasjon/scheme, Smartbriller, Stopp og iPhone-reserve. Isoler profil, historikk og alternativcache. Ordinær konfigurasjon skal beholde dagens meny/tillatelser.
3. Fullfør M2: alle formatbilder, flere koder, dårlig lys, skjuling, UPC-A/EAN-ekvivalens, fem analyser/sekund, ingen rammekø, to samsvarende live-avlesninger, tidsfrist, scan-ID, stopp ved bakgrunn/frakobling og forkasting av gamle svar.
4. M3: faktisk pakkeresolusjon av eksakt DAT 1.1.1 og binærkrav må kontrolleres før avhengigheten legges til internt. Deretter oppsett/registrering og ekte MWDATMockDevice-stream med kjent HEVC-klipp. Et app-testbilde teller ikke som Meta-mock.
5. M4: skjerm/tale fra samme vurdering, tre språk, språkgransking av thai, bekreftet lydrute og eksplisitt telefonreserve. Ingen mikrofontillatelse for talesyntese.
6. Full M5-matrise og ordinær Release-kontroll før et internt bygg erklæres klart.
7. M6: bekreft brillemodell, firmware, Meta AI, utviklertilgang i Norge og intern signering for iPhone 15 Pro. Test minst 20 pakker × tre forsøk, normalt/vanskelig lys separat, tidsavbrudd og feilidentifikasjon, lyd og kontrollert stans ved låsing. Målet i planen er minst 90 % riktig innen fem sekunder og ingen feil produktidentifikasjon.

Se fortsettelsen nedenfor for nye scheme og testresultater. Den opprinnelige oversikten ovenfor beskriver første arbeidsøkt.

## Referanser kontrollert

- [Meta DAT 1.1.1-manifest](https://raw.githubusercontent.com/facebook/meta-wearables-dat-ios/1.1.1/Package.swift): oppgir MWDATCore, MWDATCamera og MWDATMockDevice blant bibliotekene. Dette dokumenterer ikke at pakken er resolvert eller kjørbar i dette prosjektet.
- Apples lokale DocumentationSearch: VNDetectBarcodesRequest, supportedSymbologies(), VNBarcodeObservation og orientering.

## Fortsettelse: intern testinngang (14. desember 2026)

Simulatoren kjører nå tester. Før videre UI-endringer ble hele testsuiten kjørt: 118 tester, 112 bestått og seks Vision-feil (`Could not create inference context`). Bare CPU-valg fjernet kontekstfeilen, men ga ingen kode på det syntetiske bildet. Forsøk med revisjon 3 alene løste ikke problemet. Med Vision-revisjon 1 og støttet CPU på simulator bestod 118/118. Dekoderen bruker nå eksplisitt **VNDetectBarcodesRequestRevision1 på både telefon og simulator**. Enhetstesting av denne revisjonen gjenstår; CPU-valget gjelder bare simulator. Ingen feil er ignorert eller gjort om til beståtte tester.

### Implementert i fortsettelsen

- Ny `GlassesInternal`-konfigurasjon for prosjekt, app og testmål, kopiert fra dagens Debug. Egen kompilatorbetingelse `INGREDIA_GLASSES_INTERNAL`. Eksisterende Debug/Release-innstillinger er beholdt.
- Delt scheme **Ingredia Glasses Internal** bruker GlassesInternal til kjøring/testing. Arkivering er ikke aktivert i dette schemet. Ordinært **Ingredia** er nå eksplisitt delt med Debug til kjøring/testing og Release til profilering/arkivering; tidligere var schemet automatisk generert av Xcode.
- Internbygget bruker SwiftData **kun i minnet**. Det leser/skriver ikke den ordinære profil-/historikkdatabasen. Bundle ID, minimumsversjon, versjon/build og kameratillatelse er beholdt. Ingen Meta-/Bluetooth-/mikrofontillatelser eller pakker lagt til.
- `SmartGlassesTestView`: egen intern fane med Skann testbilde, Stopp og Bruk iPhone-skanner. Denne fanen og dens tekster/provider/sesjon finnes bare med intern kompilatorbetingelse.
- Testbildet genereres i minnet av `SyntheticBarcodeFixture`, delt mellom appens testinngang og tester. Den syntetiske providerens eneste vare har kode `4006381333931`, navn `Ingredia TEST` og melkeallergen. Dette er aldri et virkelig vareoppslag, selv om koden også kan finnes i eksterne databaser.
- Den interne testskjermen bruker en separat syntetisk melkeprofil. Den er ikke den lagrede personlige profilen. Ordinært scheme bruker fortsatt dagens aktive profil. Tilkobling av en fremtidig ekte brillestrøm til faktisk aktiv profil gjenstår.
- Samme `ScanProductLookup` og `ProductLookupAggregator` brukes, med injisert syntetisk provider i testinngangen og dagens standardprovider i vanlig skanning.
- `ProductResultView` brukes også for testresultatet. Ny parameter `showsAlternatives` er true for eksisterende kall; den er false for syntetiske testresultater. Da skjules alternativseksjonen, og alternativtjenesten/cachen kalles ikke. Testvaren/profilen/bildet lagres ikke.
- `GlassesTestSession`: skannings-ID, 10 sekunders frist, eksplisitt start, avbrudd og forkasting av utdaterte svar. Testskjermen stopper ved bakgrunn/inaktiv scene og når den forlates. Dette er foreløpig ikke en live-video-/Meta-sesjon.
- Tekster følger AppText/AppLanguage-mønsteret med bokmål, engelsk og thai. Thai må fortsatt språkgranskes før ekstern testing. Tale er ikke lagt til.

### Tester i fortsettelsen

| Kontroll | Faktisk resultat |
| --- | --- |
| Ordinært Ingredia, iPhone 17 iOS 27.2, før intern UI | 118/118 bestått etter Vision-justering. Resultatpakke `Test-Ingredia-2026.12.14_05-35-32-+0100.xcresult`. |
| Første kontroller etter scheme-opprettelse | Xcode lastet scheme-filene på nytt og byttet til Ingredia. 118 bestått, fire internbetingede tester fikk «No result» fordi de ikke inngår i vanlig Debug. Dette var ikke en full intern testkjøring. |
| Eksplisitt valgt Ingredia Glasses Internal, BuildProject(buildForTesting: true) | Bestått, 13,517 s, ingen feil. Logg `BuildProject-Log-20261214-054145.txt`, faktisk GlassesInternal-konfigurasjon. |
| Ingredia Glasses Internal, RunAllTests, iPhone 17 iOS 27.2 | **122/122 bestått**, ingen feil, ingen hoppet over/ikke kjørt. Resultatpakke `Test-Ingredia Glasses Internal-2026.12.14_05-41-49-+0100.xcresult`. |
| Nye interne sesjonstester | Bildet går til eksisterende allergenvurdering; ny feil fjerner forrige vare; Stopp forkaster forsinket svar; gammelt oppslag kan ikke erstatte ny vare. Alle fire bestått. |
| Intern UI, iPhone 17 iOS 27.2 | Smartbriller/status/knapper synlige uten profilopprettelse. Testbildet åpnet et stabilt Produkt-ark med Ingredia TEST, kode 4006381333931, ingredia_synthetic og «Ikke anbefalt»/Melk. Ingen utilsiktet lukking av resultatarket. Stopp viste «Skanning stoppet». Reservekamera viste «Kamera ikke tilgjengelig», som forventet i simulator. |
| Ordinær UI etter endring | Ingredia startet uten Smartbriller-fane. Skanneren åpnet med forventet kamera-utilgjengelig og knapp for manuell inntasting. Tastaturknappen åpnet «Skriv inn strekkode», tom kode ga deaktivert «Hent produkt», og Avbryt fungerte. Ingen live oppslag sendt. Begge UI-økter avsluttet. Fysisk kameraavlesning er fortsatt ikke testet. |
| Ordinær Release, BuildProject | Bestått, 22,995 s, ingen feil. Midlertidig scheme Ingredia Release Check brukte ordinær Release, simulator iPhone 17 iOS 27.2. Logg `BuildProject-Log-20261214-054555.txt`. Kontrollschemet er fjernet; ordinære scheme beholdt. |
| Release-artefakt | Info.plist bekrefter com.terjemoe.Ingredia, 1.4 (8), minimum 26.5 og bare eksisterende NSCameraUsageDescription. Ingen nye Meta-/Bonjour-/URL-oppføringer. Intern kompilatorbetingelse fraværende i bygglogg; intern testvisning, sesjon, fixture/provider og Meta-modulnavn fraværende i Release-binæren. Ingen Meta-pakke er lagt til. |
| `git diff --check` | Bestått. |

Resultatpakkene ligger under samme ActionArtifacts-rot som over, i undermappen `RunAllTests/`.

### Endrede/nye filer i fortsettelsen

- `Ingredia.xcodeproj/project.pbxproj`
- `Ingredia.xcodeproj/xcshareddata/xcschemes/Ingredia.xcscheme`
- `Ingredia.xcodeproj/xcshareddata/xcschemes/Ingredia Glasses Internal.xcscheme`
- `Ingredia/IngrediaApp.swift`
- `Ingredia/Views/RootView.swift`
- `Ingredia/Views/SmartGlassesTestView.swift`
- `Ingredia/Views/ProductResultView.swift`
- `Ingredia/Services/GlassesTestSession.swift`
- `Ingredia/Models/GlassesTestText.swift`
- `Ingredia/Scanner/BarcodeImageDecoder.swift`
- `Ingredia/Scanner/SyntheticBarcodeFixture.swift`
- `IngrediaTests/BarcodeImageTests.swift`
- `IngrediaTests/GlassesTestSessionTests.swift`
- Denne fremdriftsloggen.

### Test uten briller

1. Velg **Ingredia Glasses Internal** og simulator **iPhone 17 (iOS 27.2)** i Xcode.
2. Kjør appen. Åpne **Smartbriller**, trykk **Skann testbilde**. Forvent `Ingredia TEST` og melketreff fra eksisterende resultatvisning.
3. Lukk resultatet, prøv **Stopp**, og prøv **Bruk iPhone-skanner**. Simulatoren har ikke et fysisk kamera.
4. For ordinær app: velg **Ingredia** igjen. Intern fane finnes ikke der, og vanlig lagring/skanning brukes.

Dette tester appens **egen bildeinngang**, ikke MWDATMockDevice. M2-formatmatrise/live-stabilisering, M3 Meta-mock, M4 tale, full M5 og M6 er fortsatt ikke ferdige.

### Neste konkrete steg etter denne fortsettelsen

1. Fullfør M2-testbilder for EAN-8, UPC-A og UPC-E, tvetydige koder, to ulike koder, dårlig lys og skjuling. Test UPC-A/EAN-ekvivalens med uendret provider-kontrakt. Legg så til live-rammebegrensning og krav om to like avlesninger før oppslag. EAN-13 og fire orienteringer er allerede kjørt.
2. M3: resolv eksakt Meta DAT 1.1.1 i intern isolasjon og kontroller pakkens binærkrav. Koble en ekte MWDATMockDevice-stream til samme dekoder/oppslag. Den nåværende testknappen må ikke omtales som simulert Meta-enhet.
3. Ekte brilleinngang må bruke faktisk aktiv profil og vanlig vare-/cacheflyt. Den syntetiske testmodusen skal fortsatt holdes isolert. Tale/lydrute og full M5 følger deretter.
4. Før fysisk pilot på iPhone 15 Pro må brillemodell, firmware, Meta AI/utviklertilgang og signering bekreftes. Fysisk vanlig iPhone-skanning før/etter endringene, kameratillatelse og regresjon på virkelige pakker gjenstår. Tidligere urørt fysisk baseline kan ikke hevdes i ettertid.

Xcode er etter kontrollene tilbake på **Ingredia**, **iPhone 17 (iOS 27.2)**. Bytt til **Ingredia Glasses Internal** for bildetesten. Ingenting er arkivert, lastet opp eller publisert.

## M2 – utvidet bilde- og rammetesting (14. desember 2026)

Referanse ved start av denne fortsettelsen: **Ingredia Glasses Internal**, **iPhone 17**, **iOS 27.2**, `RunAllTests`: **122/122 bestått**.

### Implementasjon

- Ny `BarcodeReading` bevarer både Vision-symboltype, original tekstkode og en separat GTIN-identitet til sammenligning. EAN-8 og UPC-E tolkes etter symboltype, ikke bare lengde. UPC-E ekspanderes kun for kontrollsiffer/identitet; API- og cachekoden er fremdeles original tekst.
- UPC-A detekteres i faktiske Vision-tester som EAN-13 med innledende null. Identiteten sammenlignes med den 12-sifrede UPC-A-koden uten å endre eksisterende `ScanProductLookup`-kontrakt.
- `SyntheticBarcodeFixture` lager nå originale EAN-13, EAN-8, UPC-A og UPC-E-rasterbilder i minnet, to ulike koder i samme bilde, dempet lys/kontrast og en maske over midtre halvdel av koden. Ingen eksterne varebilder eller bildefiler lastes opp/lagres.
- Ny `LiveBarcodeScanner` (kun intern konfigurasjon): maksimalt én analyse under arbeid, minimum 200 ms mellom analyser, to samsvarende sammenhengende avlesninger før treff, og stopp etter treff. En ramme med annen kode begynner ny bekreftelse. Tom/ugyldig/tvetydig ramme bryter bekreftelsen.
- Rammer avvises mens en analyse kjører, også ved restart før en gammel analyse har returnert. Skannings-ID og monotont starttidspunkt beskytter mot gamle rammer, svar og forsinket start. Frist sjekkes både før og etter bildeanalyse.
- `GlassesTestSession.startLive()` returnerer en skannings-ID som adapteren må beholde og sende med hver `receiveLiveFrame(..., scanID:)`. Gamle callbacks avvises før bildeanalyse. Den synkrone mottaksporten returnerer også nil når den er opptatt; adapteren skal da slippe rammen. Ingen rammer settes i en app-kø. Live-treff gir høyst ett oppslag gjennom samme vareoppslag/resultatflyt. `stop()` avbryter, tømmer forrige produkt og gjør sene resultater ugyldige.
- Eksisterende intern skjerm stopper fortsatt ved inaktiv/bakgrunn og når den forlates. M3-adapteren må knytte kameraets frakobling og faktisk stream-opprydding til samme stopp. Det er ennå ingen Meta-kameraadapter eller live-knapp i UI; live-inngangen er kjørt gjennom tester med faktiske Vision-bilder.
- Nettfeil, ukjent vare, ugyldig kode og tidsavbrudd holdes adskilt i intern status. Eksisterende AppText-tekster gjenbrukes for nett-/oppslagsfeil. Ufullstendig produktdata går til eksisterende ukjent allergenvurdering.

### Faktiske testresultater

| Område | Resultat |
| --- | --- |
| Bildeformater | Vision leser EAN-13 4006381333931, EAN-8 96385074, UPC-A 012345678905 som EAN-13 0012345678905, og UPC-E 04252614 med korrekt symboltype/ekspansjon. |
| Rotasjon | EAN-13 lest med up/right/down/left-orientering. |
| Flere koder | To forskjellige gyldige koder i samme bilde avvises med multipleBarcodes; ingen vilkårlig vare velges. |
| Samme sifre, forskjellig symboltype | Bildet med EAN-8 og UPC-E som begge har payload 00000116, men forskjellige GTIN-identiteter, avvises som multipleBarcodes. Symbologi inngår nå i tvetydighetskontrollen. |
| Vanskelig bilde | Dempet syntetisk bilde leses korrekt. Maskert bilde gir ingen kode. Dette er ikke en måling av virkelig kamera, støy, gjenskinn eller dårlig lys. |
| Kontrollsiffer | Feil kontrollsiffer i bilde gir ingen godkjent varekode. Åttesifret UPC-E med gyldig ekspandert kontrollsiffer avvises hvis feilaktig behandlet som EAN-8. |
| UPC-A/EAN-alias | Samme GTIN-identitet verifisert fra faktiske bilder. Syntetisk provider returnerer samme produkt/allergenvurdering for begge alias og registrerer originalkodene uendret. Ekstern produktkildes aliasoppførsel er ikke testet med nettforespørsler. |
| Live-dekoder | To like faktiske Vision-rammer kreves. 200 ms-grense, bytte av kode, manglende/flere/ugyldige koder, opptatt dekoder, restart, stopp, gammel start og tidsfrist før/etter analyse er verifisert. |
| Ende til ende | Faktiske Vision-rammer går til vareoppslag først etter to treff; ingen ekstra oppslag etter treff. Flere koder bryter bekreftelsen. Stopp under rammebehandling kan ikke publisere et produkt. |
| Feil/data | Offline, ikke funnet, ugyldig kode, timeout og dårlig svar holdes adskilt. Ufullstendig vare for melkeprofil forblir unknown. |
| Samlet intern suite | **151/151 bestått**, ingen feil, hoppet over eller ikke kjørt. `RunAllTests`, Ingredia Glasses Internal, iPhone 17 iOS 27.2. Resultatpakke `Test-Ingredia Glasses Internal-2026.12.14_05-59-36-+0100.xcresult`. Inkluderer gammel kilde-callback etter restart. |
| UI-regresjon etter M2 | Intern bildetest viste stabilt produktark med Ingredia TEST, «Ikke anbefalt» og melketreff. Ferdig, Stopp og intern iPhone-reserve fungerte. Ordinær Ingredia hadde ingen Smartbriller-fane; skanner og manuell dialog/Avbryt fungerte uten innsending. Simulatorens kamera-utilgjengelig er forventet. Begge UI-økter avsluttet. |
| Ordinær Release etter M2 | `BuildProject`, 18,666 s, bestått uten feil. Logg `BuildProject-Log-20261214-060203.txt`. Kontroll av binæren bekrefter at intern livepipeline/testtyper og Meta-modulnavn mangler. Info.plist beholder com.terjemoe.Ingredia, 1.4 (8), minimum 26.5 og bare eksisterende kameratillatelse. Midlertidig Release-scheme fjernet. |
| Avsluttende diff-kontroll | `git diff --check` bestått. Ingen publisering, arkivering, kontoendring eller fysisk enhetstest. Xcode tilbake på Ingredia, iPhone 17 iOS 27.2. |

Underveis feilet én ny test fordi den behandlet UPC-E-eksempelet som en gyldig EAN-8; testen ble rettet til å bekrefte at denne tolkningen avvises. En manglende `try` og testkall uten den nye obligatoriske skannings-ID-en ble også rettet. Den endelige testkjøringen ovenfor er etter disse rettelsene. Ingen feil ble hoppet over.

### Filer i M2-fortsettelsen

- Nye: `Ingredia/Scanner/BarcodeReading.swift`, `Ingredia/Scanner/LiveBarcodeScanner.swift`, `IngrediaTests/LiveBarcodeScannerTests.swift`, `IngrediaTests/LiveScanFlowTests.swift`.
- Endret: `Ingredia/Scanner/BarcodeImageDecoder.swift`, `Ingredia/Scanner/SyntheticBarcodeFixture.swift`, `Ingredia/Services/GlassesTestSession.swift`, `Ingredia/Models/GlassesTestText.swift`, `IngrediaTests/BarcodeImageTests.swift`, denne loggen.
- Ordinær `BarcodeScannerView`, HomeView, varekilder, alternativmotor, datamodell og prosjektkonfigurasjon er ikke endret i denne M2-fortsettelsen.

Offentlig primærkilde kontrollert for UPC-E-paritet/ekspansjon: [ZXing UPCEReader](https://github.com/zxing/zxing/blob/master/core/src/main/java/com/google/zxing/oned/UPCEReader.java). Bare standardens mekaniske paritetsverdier er brukt i egen rastergenerator; ingen ZXing-avhengighet er lagt til. Apple DocumentationSearch bekreftet Vision-symboltypene og supportedSymbologies().

Neste milepæl er M3: eksakt Meta DAT 1.1.1-resolusjon, intern adapter og **ekte MWDATMockDevice-stream**. Appens egne bilde-/rammetester teller fortsatt ikke som Meta-mock. Kameratillatelse, virkelig frakobling, orientering fra kamerakilden, bakgrunnsstans med stream og fysisk iPhone 15 Pro-regresjon må verifiseres med tilkoblet kilde.

## M3 – isolert Meta-integrasjon (14. desember 2026, delvis)

### Endringer

- Eget apptarget `IngrediaMetaInternal` deler eksisterende Ingredia-kode, men inkluderer i tillegg `MetaIntegration`. Eget testtarget `IngrediaMetaTests` gjenbruker den interne testsuiten. Scheme: **Ingredia Meta Mock**. Ordinære targets har ingen Meta-produktavhengigheter eller medlemskap i MetaIntegration.
- Swift Package Manager har resolvert **Meta DAT eksakt 1.1.1**, revision `58ed4093849b0884012b501ffa5cc934c2cc4a46`. MWDATCore, MWDATCamera og MWDATMockDevice kobles bare til de nye interne targets. SDK-ens faktiske Swift-grensesnitt ble kontrollert mot installert Swift 6.4.2.
- Intern plist/entitlements inneholder Meta-callback, utviklermodus, Bluetooth/lokalnett/Bonjour, bluetooth-central, HotspotConfiguration og wifi-info. MWDAT Analytics.OptOut er satt. Ingen mikrofontillatelse lagt til. Signering og fysisk tillatelsesflyt er ikke testet.
- `MetaGlassesAdapter` kobler DeviceSession/Camera til eksisterende bildeanalyse og vareoppslag. Porten slipper rammer ved opptatt analyse og begrenser til 5 Hz. Skannings-ID, tidsfrist og generasjon avviser gamle callbacks. Kamera/sesjon stoppes ved treff, stopp og feil. Frakobling og timeout har separate statuser.
- `MetaGlassesControls` tilbyr eksplisitt mock-tilkobling og skanning, samt separat registrering/kameratillatelse for ekte briller. Callback starter ikke skanning. Ingen registrering eller kontoendring er gjennomført.
- `Resources/TestEAN13.mp4` er en lokalt generert syntetisk EAN-13-video: HEVC Main/hvc1, 720 × 1280, 7 fps, 8 sekunder, 56 rammer, uten lyd. FFmpeg kunne dekode hele filen. Det er ingen eksterne produktbilder. En separat macOS/Vision-kontroll av en dekodet ramme feilet med «Failed to create CVPixelBuffer»; avlesning av selve videofixturen er derfor ikke bekreftet.
- Den interne resultatflyten bruker fortsatt syntetisk produkt og melkeprofil. Ekte aktiv profil/ordinær vare- og cacheflyt er **ikke ferdig koblet til ekte briller**. SDK initialiseres foreløpig ved eksplisitt intern bruk, ikke ved appstart.

### Faktisk validering

| Kontroll | Resultat |
| --- | --- |
| Før ny adapter/UI | Meta-target bygget for testing, logg `BuildProject-Log-20261214-061350.txt`. **152/152 tester bestått** i `Test-Ingredia Meta Mock-2026.12.14_06-13-59-+0100.xcresult`. Dette omfatter eksisterende 151 tester og én SDK-typetest; ikke mock-stream. |
| Adapter / kameratest-kompilering underveis | Bygg bestått i `BuildProject-Log-20261214-061751.txt` og `BuildProject-Log-20261214-061844.txt`. Før siste UI-/fixture-/feilhåndteringsendringer. |
| Siste samlede Meta-bygg | Ikke bestått. Xcode kunne ikke starte swift-frontend/swift-plugin-server: «Resource temporarily unavailable», fulgt av makrofeil i eksisterende SwiftData-modeller. Siste logg `BuildProject-Log-20261214-062404.txt`. Dette dokumenterer ikke at siste Meta-kode bygger. |
| Nye kameratester | `MetaCameraFlowTests` inneholder mock → HEVC → to avlesninger → produkt/melkevurdering og avvist kameratillatelse uten gammelt produkt. **Ikke kjørt**. Feil før produktvurdering hindrer ikke lenger mock-opprydding. |
| Ordinær app etter M3-endringene | **BuildProject bestått**, 2,879 s, `BuildProject-Log-20261214-062333.txt`. Ingen ny Release-kontroll i denne fortsettelsen; M2 Release-resultatet gjelder bare daværende kode. |
| Ordinær UI etter M3 | iPhone 17 / iOS 27.2: ingen Smartbriller/Meta-fane. Skanner viser forventet kamera-utilgjengelig i simulator. Manuell reserve åpner, Hent produkt deaktivert uten kode, Avbryt returnerer uten innsending. |
| Meta UI | Ett installforsøk feilet «Launch session has not been found». Ny UI og knappeflyt er **ikke verifisert**. |

### Neste arbeid før fysisk testing

1. Få et samlet Meta-bygg gjennom etter at Xcodes prosess-/makroserverproblem er løst. Kjør hele testsuiten inkludert begge kameratestene. Bekreft at videoen faktisk leses av Vision gjennom MWDATMockDevice.
2. Verifiser intern UI, stopp/bakgrunn, frakobling, timeout, reconnect, orientering og at gamle kamerarammer aldri starter et nytt oppslag. Tidligere egne rammetester erstatter ikke disse SDK-testene.
3. Koble ekte inngang til faktisk aktiv profil og vanlig vareflyt. Avklar SDK-initialisering ved oppstart. Kontroller ny ordinær Release for fravær av Meta-biblioteker, fixture og ekstra tillatelser.
4. På iPhone 15 Pro: registrer vanlig fysisk skanning før videre fysisk brilleendring, og gjenta etterpå med de samme pakkene. Den opprinnelige urørte fysiske baseline finnes ikke og kan ikke gjenskapes i ettertid. Test tillatelse gitt/avvist, manuell reserve, produktresultat og aktiv profil.
5. Bekreft brillemodell, firmware, Meta AI/utviklertilgang, signering/callback og kameratillatelse før fysisk brilleskanning. Tale/lydrute er M4 og er ikke implementert.

Xcode er tilbake på **Ingredia**, iPhone 17. Ingen fysisk telefon eller brille er brukt. Ingenting er arkivert, lastet opp eller publisert. Eksisterende brukerendringer er bevart.

Siste filkontroll: adapteren har ingen Xcode-diagnostikker. Kameratestfilen rapporterer manglende interne typer ved kontroll med ordinær Ingredia aktiv (den ordinære modulen ekskluderer disse typene). Kontrollen er ikke en bekreftelse på feilfri kompilering under Meta-schemet; dette må avklares i det gjenstående samlede Meta-bygget. `git diff --check` bestått.

## M3 – nytt byggforsøk 14. desember 2026 kl. 06:29

Meta-bygg for testing feilet igjen før testkjøring: swift-frontend og makroserver kunne ikke startes (Resource temporarily unavailable), logg BuildProject-Log-20261214-062857.txt. Også shellens forsøk på prosessoversikt feilet med fork failed: resource temporarily unavailable; det er derfor ikke bare en SwiftData-diagnostikk. Prosessoversikt kunne ikke innhentes. Ingen prosesser ble vilkårlig drept. Xcodes StopProject stoppet app-PID 96411. Ingen nye tester eller mock-resultater kan hevdes. Scheme satt tilbake til Ingredia. Miljøet må få frigjort prosessressurser før neste samlede Meta-bygg; omstart av Xcode, eventuelt Mac, er neste praktiske tiltak dersom problemet vedvarer. Ingen publisering eller fysisk test utført.

Ordinær Ingredia: BuildProject bestått uten feil, 0,515 s, logg BuildProject-Log-20261214-062926.txt. Dette var et inkrementelt bygg og bekrefter ikke at prosessproblemet ved ny kompilering er løst. UI-/kameratesten er ikke gjentatt i denne fortsettelsen; siste dokumenterte simulatorregresjon står ovenfor.

## M3 – mock-kamerastream bekreftet 14. desember 2026 kl. 06:30

Prosessproblemet hindret ikke dette nye forsøket. `Ingredia Meta Mock`, iPhone 17 / iOS 27.2: samlet **BuildProject(buildForTesting: true) bestått**, 8,929 s, logg `BuildProject-Log-20261214-063030.txt`.

**154/154 tester bestått**, null feil, hoppet over eller ikke kjørt. Resultatpakke `Test-Ingredia Meta Mock-2026.12.14_06-30-33-+0100.xcresult`. Full testsammendrag `04D40BC4-6161-4858-891B-B0A9159BA58E.txt`.

Dette inkluderer nå faktisk `MetaCameraFlowTests/mockHEVCStreamReachesExistingProductAndAssessment()`: MWDATMockDevice pares, medfølgende HEVC-fixture strømmer via samme kameraadapter, minst to rammer analyseres, produkt 4006381333931 returneres og melk vurderes som avoid. `mockCameraPermissionDenialDoesNotPublishPreviousProduct()` består også: avvist kameratillatelse gir ingen gammel vare. Dette erstatter tidligere «ikke kjørt» for disse to testene og bekrefter videofixturen gjennom SDK/Vision i simulator, selv om den separate macOS-kontrollen tidligere feilet.

M3 er fortsatt delvis: UI-kontroll, særskilte SDK-tester for frakobling/timeout/reconnect, ordinær ny Release-kontroll og fysisk signering/registrering gjenstår. Ekte aktiv profil/ordinær produktflyt er fortsatt ikke koblet til ekte brilleinngang. Ingen fysisk telefon/brille eller publisering.

### Avsluttende M3-kontroll kl. 06:34

- Ny SDK-test `stoppingMockScanCannotPublishLateFramesAndCanReconnect()` stopper under tilkobling/skanning, venter på sene callbacks og krever tomt produkt. Ny mock-paring/skanning må deretter fullføres med riktig vare. **155/155 tester bestått**, ingen feil/hoppet over/ikke kjørt; `Test-Ingredia Meta Mock-2026.12.14_06-33-39-+0100.xcresult`. Denne testen bekrefter eksplisitt stopp/reconnect, ikke fysisk radiofrakobling eller timeout.
- UI kontrollert med skjermbilder og hierarki på iPhone 17 / iOS 27.2: Meta-mock klar → kameraskanning → Ingredia TEST 4006381333931 → Ikke anbefalt/Melk. Produktarket forble stabilt ved scrolling. Ferdig viste fullført; Stopp viste stoppet. Intern iPhone-reserve viste forventet kamera-utilgjengelig.
- Ordinær Ingredia installert/kjørt på samme simulator etterpå: ingen intern fane, kamera-utilgjengelig, manuell dialog med deaktivert Hent produkt og Avbryt tilbake hjem uten innsending. Ingen nett-oppslag eller fysisk kameratest.
- Ny ordinær **Release bestått**, 12,883 s, `BuildProject-Log-20261214-063420.txt`. Apppakken har com.terjemoe.Ingredia, versjon 1.4 (8), minimum 26.5, kun eksisterende kameratillatelse. Ingen MWDAT-, MockDeviceKit- eller interne testtype-markører i appbinæren; ingen Meta-/testvideoressurser i apppakken. Ingen Bluetooth-/lokalnett-/Bonjour-/MWDAT-/bakgrunnskonfigurasjon i ordinær plist.
- Midlertidig Release-scheme fjernet etter kontroll. Xcode tilbake på Ingredia / iPhone 17. Begge UI-sessions lukket. `git diff --check` bestått.

M3s mock-resultat og ordinære appisolasjon er nå bekreftet. Gjenstående før komplett milepæl/pilot: egne SDK-tester for uventet frakobling og tidsavbrudd, aktiv profil/vanlig produktflyt for ekte inngang, signering/registrering og fysisk kameraregresjon på iPhone 15 Pro. M4 tale er ikke påbegynt. Ingenting publisert, arkivert eller lastet opp.

## M3 – frakobling og timeout verifisert 14. desember 2026 kl. 06:40

- Ny `powerLossDuringMockStreamClearsProductAndStopsScan()` venter på faktisk SDK-streaming, slår av mock-enheten via SDK, krever disconnected, stoppet skanning og tomt produkt, også etter forsinkede callbacks.
- Ny `blankMockStreamTimesOutWithoutPublishingAndCanReconnect()` mater samme kameraadapter med lokal `MetaIntegration/Resources/TestBlank.mp4`: syntetisk hvit HEVC/hvc1-video, 720 × 1280, 7 fps, 12 sekunder, uten lyd. Krever timedOut uten vare, deretter ny mock-paring og vellykket skanning av kjent vare.
- **157/157 tester bestått**, null feil/hoppet over/ikke kjørt, Ingredia Meta Mock på iPhone 17 / iOS 27.2. Resultatpakke `Test-Ingredia Meta Mock-2026.12.14_06-39-34-+0100.xcresult`.
- Første testforsøk slo av enheten før tilkobling og forventet feilaktig timeout; SDK svarte failed direkte. Dette forsøket hadde 156 bestått / 1 feil. Timeout-fixturen ble endret til faktisk tom videostrøm; ingen forventning ble svekket eller test hoppet over. Den separate strømbruddstesten besto i begge kjøringer.
- Bare intern testfil og ny intern videofixture er endret i denne fortsettelsen; appkode og ordinær skanner er uendret. Tidligere dokumentert UI-kontroll og Release-isolasjon gjelder fortsatt appkoden. Ingen ny fysisk før-/ettertest eller UI-kjøring hevdes. Ny ordinær BuildProject er kjørt; se påfølgende resultat.

M3s simulerte kameraflyt, avslag, stopp, uventet frakobling, timeout og reconnect er nå testet. Før fysisk pilot gjenstår fortsatt ekte aktiv profil/ordinær produktflyt, signering/Meta AI-registrering/callback/tillatelser, faktisk brilleorientering/radioforhold/bakgrunn og vanlig kameraskanning før/etter på iPhone 15 Pro. M4 opplesing gjenstår. Ingen fysisk enhet brukt, ingen publisering eller opplasting. Xcode returnert til Ingredia / iPhone 17.

Ordinær BuildProject bestått uten feil, 1,310 s, BuildProject-Log-20261214-064032.txt. git diff --check bestått før loggoppdateringen.

## M4 og personlig TestFlight-pilot – arbeid 14. desember 2026

Brukeren har nå bedt om klargjøring av en intern TestFlight-beta kun til seg selv, med ekte briller senere. Dette erstatter tidligere forbud mot TestFlight for denne personlige betadistribusjonen; offentlig App Store-utgivelse er fortsatt ikke autorisert. Ingen opplasting eller testerinvitasjon er utført.

- Ny `GlassesResultMessage` bruker eksisterende vurdering og AppText-oppsett på bokmål, engelsk og thai. Skiller ingredienser, spor, utilstrekkelig informasjon, manglende allergenvalg, ingen treff, ikke funnet, offline og timeout. Kjente positive funn beholdes ved begrensede data. Teksten avsluttes med emballasjekontroll og lover ikke trygg mat.
- `GlassesSpeechController`/`GlassesSpeechView` bruker AVSpeechSynthesizer og AVAudioSession playback/spokenAudio, ingen mikrofon. Tale er av ved start. Eksakt faktisk rute må bekreftes; Bluetooth-navnet må bekreftes av personen som brillene, eller faktisk telefonhøyttaler velges eksplisitt som reserve. Tilgjengelig språkstemme kreves. Én opplesing per resultat; stopp/rutebytte/avbrudd/bakgrunn hindrer avspilling av gammelt resultat. Ingen automatisk gjenopptakelse.
- Nytt separat target/scheme **IngrediaGlassesPilot / Ingredia Glasses Pilot**, 1.4 (9), deler appkode, bruker persistent profil/historikk og vanlige ScanProductLookup/aggregator-oppslag. Aktiv profil brukes i resultatvisning, og vanlige alternativer beholdes. Mock-konfigurasjonen er fortsatt syntetisk og i minnet.
- Pilot linker kun MWDATCore og MWDATCamera. MWDATMockDevice, mock-meny, testbildeknapp, syntetisk provider og testvideoer er utelatt. Ordinær Ingredia har fortsatt ingen Meta-avhengigheter.
- Pilotens Meta-oppsett er personlig utviklermodus (MetaAppID 0). Utviklermodus i Meta AI på brillene kreves. Ordinær Meta release-channel-distribusjon krever eget MetaAppID/ClientToken/TeamID-oppsett; dette er ikke opprettet. Offisiell referanse kontrollert: https://github.com/meta/meta-wearables-dat-ios/blob/main/AGENTS.md (Developer Mode vs Production). DAT-versjon beholdt eksakt 1.1.1.
- **174/174 tester bestått**, ingen feil/hoppet over/ikke kjørt, Ingredia Meta Mock / iPhone 17 iOS 27.2: `Test-Ingredia Meta Mock-2026.12.14_07-00-27-+0100.xcresult`. Inkluderer ni språk-/resultattilfeller, seks taletillatelser/-livssyklus-tester og to historikk-/profiltester i tillegg til eksisterende suite. Dette er ikke en fysisk måling av lyd.
- Pilot-target har bygget i simulator. UI har bekreftet ingen mock/testbildeknapper, personlig pilottekst og tydelig advarsel uten allergenvalg. Ordinær kamerafallback/manuell Avbryt er gjentatt uten oppslag.
- UI fant at tale-reservebekreftelse ikke aktiverer Les opp. Første retting flyttet levetiden fra List-rad til produktark, men ny UI-kontroll viser fortsatt feilen. Diagnostikk og retting pågår; tale kan ikke hevdes ferdig eller hørt. Thai språkgransking og fysisk Bluetooth-rute gjenstår.
- Første CLI-arkivforsøk ble blokkert av sandbox. Nytt autorisert forsøk utenfor sandbox **ARCHIVE SUCCEEDED** til `/private/tmp/IngrediaGlassesPilot-1.4-9.xcarchive`. Kontrollert at arkivet ikke inneholder Mock-framework, testvideo, MockDeviceKit/GlassesFixtureProvider/SyntheticBarcodeFixture-markører. Arkivet ble startet før siste talerettelser og må bygges på nytt før eventuell opplasting. Logg `/private/tmp/ingredia-pilot-archive.log`.

Før opplasting: rett og UI-verifiser talereserven, bygg endelig pilotarkiv, kontroller ordinær Release, valider signering/distribusjon og bekreft en intern testergruppe med bare Terje. Det er ennå ikke bekreftet hvilken gruppe som skal motta bygget. Ingen passord fra chat brukes eller lagres i prosjektet. Fysisk vanlig iPhone-skanning før/etter, ekte briller/firmware/Meta AI-registrering/tillatelser/lyd og 20-pakkers pilot står fortsatt åpne.

### Pilot – sluttkontroll og faktisk TestFlight-blokkering kl. 07:08

- Talefeilen var flere automatiske Button-actions i samme List-rad. Debugdiagnosen viste at Stopp ble kalt ved andre knappetrykk. `.buttonStyle(.borderless)` gir separate handlinger; midlertidige debugprints er fjernet.
- Ny UI-kontroll **bestått**: checkAudio viste faktisk Speaker, eksplisitt telefonreserve aktiverte Les opp, ett trykk deaktiverte knappen, Stopp/lukk/ny skanning ga Tale av og deaktivert opplesing. Ingen lyd hevdes hørt. Grå statustekst gjentar foreløpig valget av telefonreserve etter bekreftelse; funksjonen virker, men ordlyden kan forbedres.
- **Endelig lokalt pilotarkiv bestått**: `/private/tmp/IngrediaGlassesPilot-1.4-9-final.xcarchive`, logg `/private/tmp/ingredia-pilot-final-archive.log`, `ARCHIVE SUCCEEDED`. Dette inkluderer den korrigerte knappestilen. Signert lokalt med utviklersertifikat; dette er ikke et distribusjonssertifikat eller en TestFlight-opplasting.
- Endelig arkivkontroll: com.terjemoe.Ingredia, 1.4 (9), minimum 26.5. Kun MWDATCore og MWDATCamera i Frameworks. Ingen MWDATMockDevice/MockDeviceKit/GlassesFixtureProvider/SyntheticBarcodeFixture-markører, ingen testvideoer og ingen mikrofontillatelse.
- **Ordinær Release bestått**, 11,342 s, `BuildProject-Log-20261214-070751.txt`. Beholder 1.4 (8), minimum 26.5, ingen Meta-framework, talekontroller eller testtyper i binæren, ingen nye Meta-/mikrofon-/bakgrunnstillatelser. Midlertidig Release Check-scheme fjernet. Xcode returnert til Ingredia / iPhone 17, UI-sessions lukket. `git diff --check` bestått.
- Lokal eksport til App Store-signert IPA ble forsøkt med destination=export og testFlightInternalTestingOnly=true, altså **uten opplasting**. Eksporten **feilet**: `No Accounts`; ingen iOS Distribution-sertifikat med privat nøkkel for teamet; App Store provisioning profile mangler Access Wi-Fi Information, Hotspot og tilhørende entitlements. Logg `/private/tmp/ingredia-pilot-export.log`. Eksportmappe `/private/tmp/IngrediaPilotExport` skal ikke omtales som en ferdig IPA.
- Brukeren må logge inn på riktig Apple Developer-konto i Xcode Settings → Accounts. Deretter må distribusjonssertifikat/profil for denne app-ID-en opprettes/oppdateres med nødvendige rettigheter og eksport kjøres på nytt. Ikke fjern Meta-rettighetene for å omgå signeringsfeilen.
- Kun-Terje-gruppe og ledig build 9 må fortsatt bekreftes i App Store Connect før opplasting. Ingen testergruppe er endret, ingen invitasjon sendt og ingen app lastet opp.

Veiledning lagt til i `INGREDIA_TESTFLIGHT_PILOT.md`. Neste handling avhenger av Apple-konto/signering og mottakergruppe, ikke av et nytt generelt publiseringssamtykke; personlig intern beta er allerede autorisert. Offentlig distribusjon er ikke autorisert. Ingen passord fra chat er brukt eller kopiert til filer.

### Ny eksportkontroll etter «neste»

Lokal eksport ble prøvd igjen med eksisterende endelig arkiv og allowProvisioningUpdates. Exit 70 / EXPORT FAILED, fortsatt No Accounts, manglende distribusjonssertifikat med privat nøkkel og App Store-profil uten Wi-Fi/Hotspot-entitlements. Logg `/private/tmp/ingredia-pilot-export-retry.log`. Ingen kildekode endret, ingen opplasting. Apple-konto må være tilgjengelig for distribusjon før eksport kan fullføres; et generelt «neste» endrer ikke denne tilstanden. Mottakergruppe med kun Terje er fortsatt ikke bekreftet.

### Distribusjonseksport lykkes etter nytt sertifikat, 14. desember 2026 kl. 07:17

Brukeren bekreftet at Apple Distribution var opprettet. Ny lokal eksport med samme endelige arkiv, destination=export og testFlightInternalTestingOnly=true: **EXPORT SUCCEEDED**, exit 0. Tidligere No Accounts-/sertifikat-/profilblokkering hindrer ikke lenger dette eksportforsøket.

- Ferdig lokal IPA: `/private/tmp/IngrediaPilotExport/IngrediaGlassesPilot.ipa`, com.terjemoe.Ingredia, 1.4 (9).
- Dekodet medfølgende profil uten nøkkelringtilgang: beta-reports-active=true, get-task-allow=false, HotspotConfiguration=true og wifi-info=true. Første forsøk med security cms ble stoppet av sandbox; OpenSSL-dekoding av samme offentlige profil lyktes. Ingen private nøkler eller kontopassord lest/eksportert.
- Kun MWDATCore og MWDATCamera medfølger; ingen Mock-framework eller testvideo.
- IPA SHA256: `8d56abc6ac848382a6603ecfff918e38c3166b7dc7edddcdc4a9a46685b24b18`.
- Eksportlogg: `/private/tmp/ingredia-pilot-export-after-certificate.log`.

Dette er lokal distribusjonseksport, ikke App Store Connect-servervalidering eller opplasting. Byggnummer 9s tilgjengelighet og mottakergruppe med bare Terje er fortsatt ikke bekreftet. Ingen opplasting, automatisk testerdistribusjon eller invitasjon er utført. Brukeren bes om gruppenavnet før distribusjon kun til seg selv kan gjennomføres.

### Mottakergruppe etter brukerens svar

Brukeren opplyser at det ikke finnes noen gruppe ennå. Foreslått personlig gruppe: `Terje – Ingredia pilot`, intern, bare Terjes konto og automatisk distribusjon avslått. Tilgjengelige verktøy har ingen App Store Connect-gruppeadministrasjon eller innlogget nettleser. Forsøk på å åpne App Store Connect via standardnettleser feilet med LaunchServices-feil -10661. Ingen gruppe er opprettet, og ingen opplasting er gjort. Brukeren veiledes gjennom Apples dokumenterte gruppeopprettelse i egen nettleser: https://developer.apple.com/help/app-store-connect/test-a-beta-version/add-internal-testers .

### Intern gruppe bekreftet og opplasting startet

Brukeren svarte «klar» etter veiledet opprettelse av `Terje – Ingredia pilot` med bare egen konto og automatisk distribusjon avslått. Opplasting av endelig arkiv 1.4 (9) er nå startet med xcodebuild destination=upload og testFlightInternalTestingOnly=true. Ingen App Store-innsending eller ekstern TestFlight er valgt. Dette endrer bare destinasjonen fra den vellykkede lokale eksporten; arkivet er uendret. Logg `/private/tmp/ingredia-pilot-upload.log`. Startet opplasting er ikke i seg selv bekreftet mottak eller ferdig prosessering. Gruppeadministrasjon utføres av brukeren i nettleseren; tilgjengelige verktøy kan ikke legge bygget i gruppen etter prosessering.

### Apples første opplastingsvalidering – versjonssperre

Opplasting av 1.4 (9) feilet med exit 70. Apple avviste pakken fordi CFBundleShortVersionString 1.4 allerede er godkjent og release train 1.4 er stengt for nye bygg. Dette er faktisk servervalidering; bygget er ikke tilgjengelig for testing. Logg `/private/tmp/ingredia-pilot-upload.log`.

Kun pilot-targetets MARKETING_VERSION ble derfor økt til **1.4.1** via Xcodes build-setting-verktøy, fortsatt build 9. Ordinær Ingredia beholder 1.4 (8). Pilotens nye simulatorbygg bestått: `BuildProject-Log-20261214-072717.txt`, 7,059 s. Nytt arkiv/opplastingsforsøk klargjøres; ingen kildekode eller vurderingslogikk endret.

Apple ga også ikke-blokkerende advarsler om manglende dSYM for de leverte binære MWDATCore-/MWDATCamera-frameworkene. Det kan begrense symbolisering av krasj inne i SDK-en. Ingen falske symbolfiler generert; appens egne symboler beholdes.

Nytt pilotarkiv **1.4.1 (9)** bestått: `/private/tmp/IngrediaGlassesPilot-1.4.1-9.xcarchive`, logg `/private/tmp/ingredia-pilot-1.4.1-archive.log`. Kontrollert versjon/build og fravær av mock-framework/testvideo. Ny intern opplasting startet med uendret testFlightInternalTestingOnly=true; logg `/private/tmp/ingredia-pilot-1.4.1-upload.log`. Xcode returnert til Ingredia/iPhone 17. `git diff --check` bestått. Ingen kildekodeendring etter de 174 beståtte testene; bare pilotens versjonsmetadata er endret.

### Intern TestFlight-opplasting lykkes – 14. desember 2026 kl. 07:31

**Ingredia Glasses Pilot 1.4.1 (9) er bekreftet lastet opp.** xcodebuild avsluttet med exit 0, `Progress 100 %: Upload succeeded.`, `Uploaded Ingredia Glasses Pilot`, `EXPORT SUCCEEDED`. Logg `/private/tmp/ingredia-pilot-1.4.1-upload.log`. Arkiv `/private/tmp/IngrediaGlassesPilot-1.4.1-9.xcarchive`.

Brukte testFlightInternalTestingOnly=true, destination=upload og manageAppVersionAndBuildNumber=false. Ingen App Store-innsending, ekstern betagruppe eller offentlig lenke. Brukeren har bekreftet opprettelse av `Terje – Ingredia pilot` med bare egen konto og automatisk distribusjon avslått. Bygget er **ikke automatisk tilordnet** denne gruppen av assistenten; gruppeadministrasjon er utilgjengelig i verktøyene. Brukeren må etter Apples prosessering velge gruppen → Builds/+ → 1.4.1 (9) → Add. Tilgjengelighet i TestFlight, eventuell export-compliance-dialog og faktisk installasjon er ennå ikke bekreftet.

To ikke-blokkerende advarsler om manglende leverandør-dSYM for MWDATCore/MWDATCamera står fortsatt i loggen. Opplastingen lyktes til tross for disse; symbolisering inne i SDK kan være begrenset. Ingen appkode endret etter de 174 beståtte testene, bare pilotens versjonsmetadata. Ordinær Ingredia er fortsatt 1.4 (8), Xcode står på Ingredia/iPhone 17.

M4/M5 er ikke fysisk godkjent: simulatoren bekrefter knapper/tekst og testlogikk, ikke hørt tale i telefon/briller. Fysisk iPhone-skanning før/etter, aktiv profil på telefonen, ekte registrering/kamera/lyd og 20-pakkers pilot gjenstår. Brukeren skal ikke forveksle vellykket TestFlight-opplasting med fysisk brillevalidering.
