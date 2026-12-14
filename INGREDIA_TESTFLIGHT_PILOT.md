# Ingredia – personlig TestFlight-pilot

Gjeldende pilotbygg: **1.4.1 (9)**, bundle ID `com.terjemoe.Ingredia`. Versjon 1.4 ble avvist av Apple fordi den versjonen allerede er godkjent og stengt for nye bygg. Ikke bruk den gamle 1.4-IPA-en til ny opplasting.
Scheme: **Ingredia Glasses Pilot**. Dette er en personlig utviklerpilot, ikke offentlig App Store-utgivelse. Opplasting og tilgjengelighet i TestFlight må bekreftes separat; et lokalt arkiv betyr ikke at bygget er lastet opp.

## Skille mellom byggene

| Scheme | Data og funksjon | Distribusjon |
| --- | --- | --- |
| Ingredia | Vanlig app uten Meta | Uendret ordinær app |
| Ingredia Meta Mock | Syntetisk vare/melkeprofil, midlertidig datalager og testvideo | Bare lokal testing |
| Ingredia Glasses Pilot | Aktiv profil, vanlige varekilder, varig historikk, ekte Meta-kamera og valgfri opplesing | Planlagt intern TestFlight kun for Terje |

Pilotbygget inneholder ikke MWDATMockDevice, mock-meny eller testvideo. Det bruker samme app-ID og datamodell som vanlig Ingredia. Ikke slett appen for å bytte bygg; da kan lokal historikk/profil forsvinne.

## Før opplasting

- Fullfør skjermtesten for eksplisitt valg av telefonhøyttaler og én opplesing per resultat.
- Kontroller endelig lokalt arkiv, signering og eksportvalidering. Sjekk at build 9 er ledig i App Store Connect; øk byggnummeret hvis det allerede er brukt.
- Velg en intern testergruppe som bare inneholder Terje. Ikke legg bygget i en automatisk gruppe med andre testere. Bruk TestFlight Internal Only; ingen ekstern lenke eller App Store-innsending.
- Alle Apple-/nøkkelringpassord skrives direkte i Apples vindu. Ingen passord skal legges i kildekode, dokumentasjon eller chat.

## Test på iPhone 15 Pro før brillene kommer

1. Installer betaen fra den interne TestFlight-gruppen når bygget faktisk er tilgjengelig.
2. Åpne Profil og kontroller aktiv profil, allergenvalg og spor-innstilling. En tom profil gir ikke en allergivurdering.
3. Test vanlig skanning i Skann-fanen på de samme matvarepakkene før fysisk brillepilot. Test tillatelse, manuell reserve, resultat, historikk, alternativer og språk. Noter resultatene. Den opprinnelige urørte fysiske baseline finnes ikke og kan ikke hevdes i ettertid.
4. Tale er av ved start. I resultat fra Smartbriller: Kontroller lydutgang, velg telefonhøyttaler eksplisitt hvis den er faktisk utgang, og trykk Les opp resultatet. Teksten skal være identisk med den viste oppsummeringen. Stopp tale og lukk resultatet ved behov. Ingen automatisk gjenopptakelse etter avbrudd/rutebytte.

## Når brillene kommer

- Bekreft støttet modell, firmware og Meta AI-tilgang i Norge. Koble brillene til iPhone via Meta AI og aktiver utviklermodus for det paret. Pilotens MetaAppID er 0; vanlig Meta release-channel-distribusjon er ikke konfigurert.
- I Smartbriller: Registrer ekte briller i Meta AI, returner til Ingredia, be eksplisitt om kameratillatelse og trykk deretter Skann vare. Registreringsretur starter ikke kameraet automatisk.
- Kameratilkobling bekrefter ikke lydruten. Velg brilleutgangen i Kontrollsenter, kontroller utgangen i resultatet og bekreft at det viste Bluetooth-navnet faktisk er brillene. Velg telefonhøyttaler som reserve bare når du ønsker det og den er faktisk utgang.
- Ingen stemme for valgt språk: bruk teksten på skjermen. Thai må språkgranskes før testing med andre personer. Fysisk Bluetooth-lyd og uttale er ikke dokumentert som testet.
- Test 20 kjente matvarepakker, tre forsøk per pakke, og noter korrekt kode/produkt, tid, timeout, gjenskinn/buet emballasje og lys. Mål: minst 90 % riktig innen 5 sekunder i normalt lys og ingen feil produktidentifikasjon. Regn timeout som forsøk.
- Test avslag, fysisk frakobling, ny tilkobling, bakgrunn/låsing og lydbrudd. Appen skal stanse kontrollert; ingen påstand om låseskjermstøtte.

Ved problemer: slå av tale, stopp Smartbriller og bruk vanlig Skann-fane. Vurderingen er basert på eksterne produktopplysninger og aktiv profil; kontroller alltid emballasjen.

## Faktisk status etter eksportforsøk 14. desember 2026

Endelig lokalt arkiv finnes på `/private/tmp/IngrediaGlassesPilot-1.4-9-final.xcarchive`. Taleknapper er UI-verifisert etter retting. 174 interne tester består. Ordinær Release og pilotens fravær av mock/testvideo er kontrollert.

**Ikke lastet opp. Ingen ferdig distribusjonssignert IPA.** Lokal eksport feilet med No Accounts, manglende distribusjonssertifikat og en App Store-profil uten Access Wi-Fi Information/Hotspot-rettigheter. Logg inn på riktig Apple Developer-konto i Xcode → Settings → Accounts. Opprett/oppdater sertifikat og App Store-profil med disse rettighetene, og kjør eksport på nytt. Ikke fjern rettighetene fra appen.

Bekreft at build 9 er ledig og at mottakergruppen bare inneholder Terje før opplasting. Kontroller eventuell automatisk distribusjon til interne grupper. Dette er ikke gjort ennå.

## Oppdatert status etter Apple Distribution-sertifikat

Lokal eksport lykkes nå: `/private/tmp/IngrediaPilotExport/IngrediaGlassesPilot.ipa`, versjon 1.4 (9). Medfølgende distribusjonsprofil har nødvendige Wi-Fi/Hotspot-rettigheter, beta-reports-active og get-task-allow=false. Mock/testvideo er ikke med.

**Fortsatt ikke lastet opp.** Før opplasting må en gruppe med bare Terje og tilgjengelig buildnummer bekreftes. Lokal eksport erstatter ikke Apples servervalidering. Tidligere eksportfeil ovenfor er historikk; siste eksport har lykkes.

## Siste status: 1.4.1 (9) lastet opp til intern TestFlight

Apple bekreftet **Upload succeeded** 14. desember 2026 kl. 07:31. Logg `/private/tmp/ingredia-pilot-1.4.1-upload.log`. Bygget er Internal Only. Ingen offentlig utgivelse eller ekstern distribusjon.

Når Apple er ferdig med prosessering: App Store Connect → Ingredia → TestFlight → Terje – Ingredia pilot → Builds/+ → velg **1.4.1 (9)** → Add. Gruppen er brukerbekreftet med bare Terje og automatisk distribusjon av. Gruppekoblingen kan ikke utføres fra assistentens tilgjengelige verktøy og er ennå ikke bekreftet. Deretter kan Terje åpne TestFlight på iPhone 15 Pro og installere. Ved Processing må prosessering fullføres; ved Missing Compliance må krypteringsopplysninger avklares før testing.

To advarsler gjelder manglende leverandør-dSYM for Meta-frameworkene. De blokkerte ikke opplastingen, men kan begrense krasjsymbolisering inne i SDK-en. Fysisk kamera og hørt tale er fortsatt ikke verifisert.
