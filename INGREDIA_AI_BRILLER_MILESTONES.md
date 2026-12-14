# Ingredia + AI-briller – milepæler for eksisterende iOS-app

**Arbeidsordre for Codex på Mac mini · 14. desember 2026**

Kjør planen i **det eksisterende Ingredia-prosjektet** som Terje har under Desktop/Skrivebord → my Apps. Åpne mappen med det faktiske Xcode-prosjektet. Opprett ikke en ny Ingredia-app. For denne oppgaven erstatter denne filen den tidligere planens instruks om et separat prototypeprosjekt.

## Mål og omfang

I et internt Ingredia-bygg åpner brukeren **Smartbriller**, trykker **Skann vare** og peker brillekameraet mot én strekkode. Ingredia bruker sitt eksisterende vareoppslag og den aktive allergiprofilen. Resultatet vises i appen og kan leses opp gjennom en bekreftet lydutgang. Den vanlige iPhone-skanneren fungerer som før.

Bruk Xcode 27. Målet er ett internt bygg der testbilder, simulerte Meta-briller og ekte briller bruker samme vare- og allergenflyt. Låst iPhone, bakgrunnsskanning, talekommandoer, OCR, restaurantmodus og generative allergivurderinger er utenfor første leveranse. Ikke kjøp utstyr, opprett kontoer, endre produksjonstjenester, last opp til TestFlight eller send inn til App Store under denne arbeidsordren.

## Arbeidsordre for Codex

- Start direkte med M0, og gjennomfør M0–M5 etter tur der miljøet tillater det. Fortsett med det som kan bygges og testes uavhengig dersom Meta-pakken, signing eller simulatoren blokkerer en del. M6 trenger fysisk utstyr. M7 er overlevering.
- Før INGREDIA_AI_BRILLER_PROGRESS.md med milepælstatus, faktiske testkommandoer og resultater, åpne punkter og endrede filer. Bruk **bestått**, **delvis**, **blokkert** eller **ikke kjørt**. Skill mellom appens egne testbilder, Metas MockDeviceKit og ekte briller.
- Behold eksisterende bundle ID, versjon/build, distribusjonsscheme, språk, lokal lagring og eventuell synkronisering. Ikke endre minimumsversjon, iCloud-entitlements eller datamodell for å få SDK-et til å bygge. Isoler Meta-avhengigheter i en intern Xcode-konfigurasjon eller et internt target i samme prosjekt hvis det trengs. Bevar alle eksisterende arbeidsendringer. Ikke bruk git reset, clean, tvungen checkout eller push.
- Bruk syntetiske produkter og testprofiler i automatiske tester. Skann kun etter brukerens valg, mens appen er aktiv. Ikke lagre eller laste opp kamerabilder, og ikke logg allergiprofiler, nøkler eller kamerarammer.

## M0 – Finn faktisk kode og mål utgangspunktet

1. Les AGENTS.md og repoets prosjektinstrukser. Kjør pwd, git status --short der Git er i bruk, xcodebuild -version og xcrun simctl list devices. Finn riktig .xcodeproj eller .xcworkspace og kjør xcodebuild -list for å finne de faktiske schemene. Velg tilgjengelig iOS 27-simulator. Hvis terminalstart feiler, noter feilen og bruk Xcodes enhetsvelger eller DeviceHub hvis tilgjengelig.
2. Finn eksisterende kode for iPhone-skanning, vareoppslag og eventuell cache, profil og allergenvurdering, resultatvisning, alternativer, innstillinger, språk og tester. Dokumenter den reelle flyten fra strekkode til resultat. Ikke anta at filnavn fra tidligere prototype eller MVP fortsatt finnes.
3. Kjør ordinært bygg og eksisterende tester som referanse. Prøv vanlig skanning og oppslag om mulig. Noter om det kjente problemet med ulike alternativer ved gjentatt skanning lar seg reprodusere. Ikke omskriv alternativmotoren som del av denne oppgaven.
4. Bruk en avgrenset branch, for eksempel feature/ingredia-meta-glasses, dersom repoets status og arbeidsflyt tillater det. Ta hensyn til eventuelle pågående endringer.

**Ferdig når** riktig prosjekt, dagens kodeflyt, testutgangspunkt og eksisterende feil er dokumentert.

## M1 – Koble nye innganger til eksisterende Ingredia

- Finn stedet der dagens skanner leverer en ferdig strekkode. Legg til et lite felles inngangspunkt der det trengs. Gjenbruk samme produktoppslag, produktkilde, cache, profil, regelmotor og resultatvisning. Ikke innfør en parallell produktdatabase eller et nytt sett allergenregler. Hold strekkoden som tekst og behold innledende nuller.
- Hvis normalisert strekkode trengs internt, skill den fra strengen dagens API eller cache forventer. Ikke endre eksisterende oppslagskontrakt eller cacheformat uten konkret behov og tester.
- Legg til **Smartbriller** i intern konfigurasjon, med **Skann testbilde**, **Stopp** og **Bruk iPhone-skanner**. Den ordinære appen skal ikke få menyen eller nye tillatelser. Sett inn testdata uten å skrive til ekte profil, historikk eller produksjonscache.
- Skriv regresjonstester som sammenligner oppslag og allergenvurdering når samme kode kommer fra iPhone og den nye testinngangen.

**Ferdig når** en testkode går gjennom den faktiske Ingredia-flyten uten Meta-pakken, og iPhone-skanning fortsatt fungerer som før.

## M2 – Les strekkoder med Apple Vision

- Bruk VNDetectBarcodesRequest. Prioriter EAN-13, EAN-8 og UPC-A, og test UPC-E eksplisitt dersom formatet støttes. Bruk Vision-observasjonens symboltype når kodens lengde er tvetydig. Valider kontrollsiffer. Verifiser at UPC-A og samme kode med innledende null gir samme produkt, uten å endre produktkildens oppslagsformat utilsiktet.
- Analyser riktig orienterte rammer utenfor hovedtråden, én ramme om gangen uten kø. Begynn med omtrent fem analyser per sekund. Krev to samsvarende avlesninger for live-video. Dersom flere ulike koder vises, be brukeren sikte på én. Velg aldri vilkårlig kode. Gyldig kode fra et enkelt testbilde kan gå rett til oppslag.
- Bruk en skannings-ID til å forkaste forsinkede bilder, oppslag og talemeldinger. Sett en tidsfrist. Stopp skanning ved treff, brukeravbrudd, frakobling eller når aktiv skanning forlater forgrunnen. Vis aldri forrige vare som resultat ved en ny feil.
- Lag egne testbilder med kjent fasit. Test gyldige formater, rotasjon, flere koder, tomt bilde, dårlig lys og delvis skjult kode. Skill mellom ugyldig kode, kode uten varetreff, manglende nett og ufullstendige varer.

**Ferdig når** faktiske Vision-tester er kjørt og et testbilde går hele veien til Ingredia-resultatet. Inntil dette er kjørt i Xcode, står testen som ikke kjørt.

## M3 – Koble til Meta og test med MockDeviceKit

1. Metas endringslogg oppgir DAT **1.1.1** fra 8. desember 2026. Start med eksakt tag 1.1.1. Det versjonerte pakkemanifestet inneholder MWDATCore, MWDATCamera og MWDATMockDevice. Verifiser faktisk pakkeresolusjon og iOS-/Xcode-krav i prosjektet. Behold Package.resolved i tråd med repoets praksis. Ikke bytt stille til main eller øk produksjonsappens iOS-minimum.
2. Konfigurer SDK, unik callback-URL og registrering i Meta AI for internbygget. Match URL-scheme med MWDAT.AppLinkURLScheme. Følg versjonens offisielle krav til Bluetooth, lokalt nettverk, Bonjour, Hotspot Configuration og Access Wi-Fi Information. I Metas BLE + Wi-Fi-oppsett går kamerarammer over Wi-Fi. Opplesing krever ikke at appen får mikrofontilgang.
3. Skill registrering, kameratillatelse, enhetsvalg, sesjon og videostrøm. Vent på startet sesjon før du kobler til kamera. Start ikke skanning automatisk når Meta AI returnerer til Ingredia. Vis forståelig status ved avslag, frakobling, manglende briller eller tidsavbrudd, og tilby iPhone-skanning. Stopp kamera og rydd opp sesjon og lyttere. Slå av SDK-analyse med det dokumenterte, versjonsspesifikke valget der det støttes.
4. Bruk MWDATMockDevice bare i intern debug eller test. Par en simulert modell og mat kameraet med et medfølgende HEVC-testklipp som viser en kjent strekkode. Bruk den samme brilleadapteren og Vision-dekoderen som for ekte briller. Verifiser at ordinær distribusjon ikke linker mockbiblioteket og ikke har testserver, mockmeny eller nye Meta-tillatelser.
5. Test avslag, frakobling, tidsavbrudd og ny tilkobling. En test med appens egen bildeinngang er nyttig, men teller ikke som bestått MockDeviceKit-test.

**Ferdig når** Metas simulerte kamerastream går helt til riktig Ingredia-resultat og ordinær appkonfigurasjon fortsatt bygger uten Meta-tillatelser.

## M4 – Vis og les opp samme allergeninformasjon

- Skill **inneholder**, **kan inneholde spor**, **ingen treff i tilgjengelige opplysninger**, **utilstrekkelige eller motstridende opplysninger** og **produkt ikke funnet**. Hold nettverksfeil og eventuell utdatert cache adskilt fra et sikkert oppslag. Behold kjente positive funn selv om andre opplysninger mangler. Tomme felter eller manglende aktiv profil er ikke bevis på at en vare er trygg.
- Bruk samme vurdering for skjerm og tale. Eksempler: «Produktdataene oppgir at varen inneholder melk. Sjekk emballasjen.» «Opplysningene er utilstrekkelige. Sjekk emballasjen.» «Ingen treff i tilgjengelige opplysninger. Sjekk emballasjen.» Ingen meny, melding eller ikon skal kalle en vare «trygg å spise». Ikke bruk AI til å gjette.
- Bruk Ingredias eksisterende lokaliseringsoppsett. Legg til bokmål, engelsk og thai. Bruk AVSpeechSynthesizer og tilgjengelig stemme for valgt språk. Behold teksten dersom stemmen mangler. Språkgransk thai før ekstern testing.
- Bekreft faktisk lydutgang via AVAudioSession, uavhengig av status for kameraet. Les opp gjennom bekreftet brilleutgang eller gjennom telefonhøyttaleren dersom brukeren eksplisitt har valgt det som reserve. Tale skal kunne slås av. Stopp pågående tale ved ny skanning, avbrudd eller ruteendring. Spill ikke opp gammel vare på nytt.

**Ferdig når** skjerm og tale formidler samme resultat på alle tre språk, og gamle eller ufullstendige svar ikke gir misvisende klarsignal. Fysisk Bluetooth-lyd testes i M6.

## M5 – Testmatrise før første interne bygg

| Område | Sjekk som må kjøres |
| --- | --- |
| Eksisterende Ingredia | Ordinær iPhone-skanning, vareoppslag, profil, innstillinger, språk, cache og visning av alternativer. Sammenlign med M0. |
| Delt flyt | Samme kode fra iPhone, testbilde og Meta-mock gir samme resultat når data og profil er like. |
| Allergener og offline | Treff, spor, begge samtidig, ukjent vare, tom profil, ufullstendig data, cached vare offline og vare uten nett eller lokal kopi. |
| Kamera | Rotasjon, to koder, tomt bilde, frakobling, avslag, tidsavbrudd, ny skanning og forsinket gammelt svar. |
| Tale og språk | Bokmål, engelsk og thai. Tale av/på, manglende stemme, endret lydrute og høyst én opplesing per ferdig resultat. |
| Bygg | Bygg og kjør tester i internt scheme. Bygg ordinær Release. Kontroller at ordinær konfigurasjon ikke har mock, brillemeny eller Meta-tillatelser. |

Noter nøyaktig scheme, faktisk simulator og hvilke tester som kjørte, gjerne med resultatpakke fra xcodebuild. Skill eksisterende feil fra regresjoner.

## M6 – Test på Terjes iPhone 15 Pro med ekte briller

- Før kjøp eller lån, bekreft modell, firmware, Meta AI, relevant utviklertilgang og tilgjengelighet i Norge. Bruk én bekreftet modell på iPhone 15 Pro med riktig signering for internbygget. Test med appen åpen. Lås telefonen én gang for å verifisere kontrollert stans, ikke for å hevde låseskjermstøtte.
- Test minst 20 matvarepakker med kjent strekkode, tre forsøk per pakke. Inkluder små koder, blank emballasje og buede pakker. Registrer korrekte lesninger, feil identifikasjon, tidsavbrudd og skannetid. Rapporter vanskelig lys separat.
- Foreslått grense for videreføring er **minst 90 % riktig innen 5 sekunder i normalt lys, og ingen feil produktidentifikasjon i hele piloten**. Ta med også forsøk som ender i tidsavbrudd. Test faktisk lyd i brillene, lydbrudd, valgt telefonreserve og opplesing på alle tre språk.
- Uten fysisk utstyr eller tilgang står testen som **blokkert**. Skriv hva som er klart, og hvilken modell, telefon og konfigurasjon som gjenstår. En bestått pilot dokumenterer skanneflyten, ikke at de eksterne produktdataene er komplette.

## M7 – Overlevering

- Gi Terje et kort svar med hva som virker, hvilke tester som er kjørt, hva som gjenstår og nøyaktig hvilket scheme og hvilken enhet han skal velge i Xcode. Vis hvordan han tester først uten briller og deretter med briller. Dokumenter hvordan funksjonen slås av, slik at vanlig iPhone-skanning kan brukes videre.
- Før eventuelt senere TestFlight eller App Store må distribusjon med Meta, personvern, språkgransking og produktdatakvalitet avklares. Ikke publiser under denne arbeidsordren.

## Offisielle referanser

- [Meta DAT 1.1.1 – versjonert pakkemanifest](https://raw.githubusercontent.com/facebook/meta-wearables-dat-ios/1.1.1/Package.swift)
- [Meta DAT for iOS – endringslogg](https://github.com/meta/meta-wearables-dat-ios/blob/main/CHANGELOG.md)
- [Meta DAT for iOS – oppsett, MockDeviceKit og kamera](https://github.com/meta/meta-wearables-dat-ios/blob/main/AGENTS.md)
- [Apple Vision – strekkodedeteksjon](https://developer.apple.com/documentation/vision/vndetectbarcodesrequest)
- [Apple AVFAudio – talesyntese](https://developer.apple.com/documentation/avfaudio/avspeechsynthesizer)
- [Apple AVFAudio – lydutgang og ruteendringer](https://developer.apple.com/documentation/avfaudio/avaudiosession/currentroute)
- [Mattilsynet – forskjellen på allergenmerking og spormerking](https://www.mattilsynet.no/mat-og-drikke/merking-av-mat/spor-av-merking-spormerking/forskjellen-mellom-allergenmerking-og-spor-av-merking)
