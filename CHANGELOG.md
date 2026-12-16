# Wat is er nieuw?

<!-- For the maintainer: one section per version, "## X.Y.Z", newest first,
in Dutch and written for colleagues: a few lines on what they notice, without
technical details, links or headings of level 1 or 2.
tool/check_version.dart (CI) fails without a section for the version in
pubspec.yaml. The release workflow puts the section at the top of the release
notes, under "## Nieuw in deze versie" (tool/release_notes.dart), and a server
of an older version shows it when it announces the update. -->

## 0.12.0

- Leerlingvolgsysteem: met de nieuwe instelling "Leerlingvolgsysteem:
  notities schrijven" schrijft Claude een notitie in het dossier van een
  leerling, in een categorie waarin je mag schrijven. Dat kan alleen als ook
  "Leerlingvolgsysteem" aan staat. Beide staan standaard uit. Claude schrijft
  alleen wat jij dicteert of goedkeurt, en pas na jouw bevestiging.
- Claude past zo'n notitie ook aan, en toont ze eerst zoals ze is en zoals
  ze wordt. Verwijderen kan ook, maar dat is voor altijd: het
  leerlingvolgsysteem heeft geen prullenbak.
- Bestanden van je pc voegt Claude als bijlage aan een notitie toe, en een
  bijlage haalt het weg als je dat vraagt.
- "Werkt mijn Smartschool-verbinding?" zegt nu hoeveel klassen je in het
  leerlingvolgsysteem mag zien. Mag je er geen enkele zien, dan zegt het dat
  ook, in plaats van te doen alsof alles werkt.

## 0.11.0

- Planner: Claude zet een eigen afspraak in je planner, zoals een toezicht
  tijdens de examens of een vergadering, pas na jouw bevestiging. Dat kan op
  een uur of voor hele dagen, met een lokaal van de school of een plaats die
  je zelf typt, en met wat uitleg. Zet je de afspraak op privé, dan zien
  anderen die jouw planner kunnen bekijken ze niet. Claude nodigt niemand
  uit, en een lokaal wordt niet gereserveerd: de afspraak staat wel in de
  planner van dat lokaal.
- Claude verplaatst zo'n afspraak ook, geeft ze een andere naam, uitleg of
  plaats, en zet ze in de prullenbak van je planner.
- Planner: Claude zet ook een eigen to-do in je planner, vinkt ze af (of
  weer aan) zonder bevestiging te vragen, past ze aan en zet ze in de
  prullenbak. Je to-do's staan voortaan ook in wat Claude van je planner
  toont, met of ze al af zijn.
- Een planner waarin een plaats staat die iemand zelf typte, bijvoorbeeld de
  planner van een lokaal, kon Claude niet altijd lezen. Dat werkt nu.

## 0.10.0

- Berichten: Claude toont je eigen groepen uit "Mijn groepen" in je
  Smartschool-profiel, en wie er in een groep zit. Vraag je een bericht aan
  "mijn groep Projectwerk", dan weet Claude zo welke groep je bedoelt en naar
  wie het bericht gaat.
- Claude maakt ook een nieuwe eigen groep voor een project of een uitstap,
  geeft een groep een andere naam of omschrijving, en verwijdert een groep
  die je niet meer nodig hebt, telkens pas na jouw bevestiging. Een
  verwijderde groep gaat niet naar een prullenbak: hij is weg, met wie erin
  zat.
- Claude zet ook mensen van je school in een eigen groep, en haalt er
  iemand uit, pas na jouw bevestiging. Vindt Claude voor een naam meer dan
  een persoon, of niemand, dan vraagt Claude wie je bedoelt. Wie al in de
  groep zit, of er niet in zit, meldt Claude gewoon. Mensen van een andere
  school van je scholengroep zet Claude niet in een groep.

## 0.9.0

- Berichten: Claude vindt nu ook mensen van de andere scholen van je
  scholengroep, en kan hen een bericht sturen. Daarvoor zet Claude in
  Smartschool even het vinkje "Toon personen van andere scholen" aan, en
  daarna terug zoals het stond.
- Biedt Smartschool die andere scholen niet aan, bijvoorbeeld omdat je school
  geen scholengroep heeft, dan zegt Claude dat. Lukt het terugzetten van het
  vinkje niet, dan zegt Claude of je het zelf moet aan- of uitvinken, en
  waar.

## 0.8.0

- Leerdoelen: Claude kan de eindtermen, de leerplannen en de minidatabanken
  van de school doorzoeken, en toont welke doelen een lesfiche of een les in
  je planner heeft. Je kunt Claude ook doelen laten koppelen aan een lesfiche
  of aan een les.
- Lesfiches: labels bekijken, op je lesfiches zetten en een eigen label maken;
  een lesfiche kopiëren; de prullenbak bekijken en lesfiches eruit terugzetten.
- Planner: één lesfiche in één keer in meerdere lesuren plannen, bijvoorbeeld
  in al je parallelklassen. Een les die al in een lesuur staat, wordt alleen
  vervangen als je dat uitdrukkelijk vraagt. Een les die je in de planner
  typte, kun je bewaren als lesfiche.
- Jaarplannen in Lesfiches: een jaarplan maken met lesclusters, er titels en
  lesfiches in zetten, doelen aan een cluster geven, en een cluster plannen
  voor een klas over een periode.
- Puntenboek: projecten ("Projecten", zoals Digitale vaardigheden) bekijken en
  leerlingen per leerdoel beoordelen. De gewone puntenboektools verwarren een
  projectperiode niet langer met een periode voor punten.
- Er is nu ook een versie voor Linux, voor wie Claude of een ander programma
  op Linux gebruikt.

## 0.7.1

- Planner en puntenboek werken weer. Sinds Smartschool onlangs zijn pagina's
  veranderde, lukte het niet meer om je eigen planner te bekijken, er iets in
  te plannen of te wijzigen, je puntenboeken te openen en de verbinding te
  controleren.
- Verandert Smartschool zijn pagina's nog eens zo, dan zegt Claude dat, en
  dat een nieuwere versie kan helpen, in plaats van een onverwachte fout te
  melden.
- Leerlingvolgsysteem, handelingsplan: de punten die je zelf schreef, staan
  eerst. Zoeken op een vak vindt ook de punten die voor dat vak gepland zijn.

## 0.7.0

- Puntenboek, rapporten: per leerling de punten tot nu toe en het
  vakcommentaar bekijken, en het vakcommentaar schrijven, wijzigen of wissen
  dat op het rapport komt (telkens pas na jouw bevestiging).
- Puntenboek, gedeelde puntenboeken: de puntenboeken die een collega met je
  deelde, zoals het gedragspuntenboek voor een co-titularis. Je ziet ze apart,
  met de eigenaar en of je mag lezen of ook schrijven. Wijzigen kan alleen
  waar je schrijfrecht hebt.
- Puntenboek: bij evaluaties met een schaal zie je per leerling de waardering
  met haar naam, en je kunt er feedback geven. Een waardering zelf ingeven
  kan nog niet.
- Puntenboek: een puntenboek met alleen rapporten, zoals Gedrag, opent nu
  gewoon. Is je sessie bij Smartschool verlopen, dan meldt de server zich
  vanzelf opnieuw aan in plaats van een foutmelding te geven.

## 0.6.0

- Leerlingvolgsysteem, alleen met Leerlingvolgsysteem aan (het staat
  standaard uit): een leerling opzoeken en het dossier lezen van de
  leerlingen die je in het leerlingvolgsysteem mag zien, met de notities,
  de resultaten in alle vakken, het handelingsplan en de afwezigheden.
  Claude kan in het leerlingvolgsysteem niets wijzigen. Vertrouwelijke
  notities en de reden van een afwezigheid blijven weg, tenzij je er
  uitdrukkelijk om vraagt. Lees eerst het stuk over privacy in de
  handleiding voor je het aanzet.

## 0.5.0

- Puntenboek, voor elke leerkracht (je hoeft niets aan te zetten): je eigen
  puntenboeken in Skore bekijken, met de evaluaties, de punten en de
  feedback van je leerlingen. Een nieuwe evaluatie maken, punten ingeven en
  een leerling feedback geven, telkens pas na jouw bevestiging. Een nieuwe
  evaluatie blijft ongepubliceerd: dat doe je zelf in Smartschool.
- Planner: je ziet wanneer leerlingen de bijlagen en weblinks van een
  geplande les of taak zien.
- Planner: een aanpassing met aanhalingstekens in de info wordt nu ook als
  bewaard gemeld.

## 0.4.0

- Lesfiches: een lesfiche volledig lezen, met zijn bijlagen. Nieuwe
  lesfiches maken, ze aanpassen (ook hun weblinks en bijlagen) en naar de
  prullenbak verplaatsen (telkens pas na jouw bevestiging).
- Intradesk: mappen, weblinks en bestanden toevoegen aan een map, en ze naar
  de prullenbak verplaatsen (pas na jouw bevestiging).
- Berichten: bijlagen meesturen met een nieuw bericht of een antwoord.
  Berichten in mappen die je zelf maakte, worden nu ook gevonden, en je kunt
  ze markeren, een vlag geven en naar de prullenbak verplaatsen.
- Aanwezigheden: bij een klasgroep zie je welke klassen erin zitten, en van
  elke leerling de officiële klas.

## 0.3.0

- Berichten: nu ook als gelezen of ongelezen markeren, een vlag geven, naar
  de prullenbak verplaatsen en nieuwe berichten versturen aan personen en
  groepen (pas na jouw bevestiging).
- Planner: je eigen planner bekijken en die van klassen, collega's en
  lokalen. Per dag zien welke toetsen en taken een klas al heeft. Je lesuren
  invullen met lessen of lesfiches, en toetsen en taken plannen voor je
  klassen (telkens pas na jouw bevestiging).
- Skore-beheer: een nieuwe schakelaar voor wie in Skore de rechten heeft voor
  puntenbeheer. Leerkrachten aan vakken koppelen en puntenboeken delen.
- Aanwezigheden: een nieuwe schakelaar voor wie de halve-dagaanwezigheden
  registreert. Leerlingen als te laat of weer als aanwezig markeren.
- Leerlingen kunnen nu ook inloggen, zonder 2FA-sleutel.
- De melding van een nieuwe versie geeft een directe downloadlink en zegt wat
  er nieuw is.

## 0.2.0

- Werkt nu ook in de ChatGPT-app en in Codex. Download `smartschool-mcp.exe`
  en dubbelklik erop om het te installeren.
- Is er een nieuwe versie, dan meldt ChatGPT dat ook, met wat je moet doen om
  bij te werken.

## 0.1.0

- De eerste versie, voor Claude Desktop.
- Berichten lezen, doorzoeken, archiveren en beantwoorden (pas na jouw
  bevestiging), en bijlagen bewaren.
- Intradesk doorzoeken en bestanden lezen of bewaren: Word, Excel,
  PowerPoint, PDF, tekst en afbeeldingen.
