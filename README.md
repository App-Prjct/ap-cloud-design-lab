# Import di un ambiente AWS reale: cosa fa lo script di raccolta

AP Cloud Design Lab può ricostruire la rete di un account AWS reale a partire dal file prodotto da `apcdl-export.sh`, uno script bash da lanciare in AWS CloudShell. Questa pagina spiega cosa legge, cosa non legge mai e dove finiscono i dati, così puoi decidere se usarlo e verificarlo da solo.

## In breve

- **Solo lettura.** Lo script usa esclusivamente operazioni `describe-*`, `get-*`, `list-*` e `search-*` della AWS CLI. Ogni chiamata passa dalla funzione `ro()`, che rifiuta qualsiasi altra operazione prima che arrivi ad AWS. Non crea, modifica o cancella risorse, non crea ruoli e non ne assume altri.
- **Nessun segreto.** Pre-shared key delle VPN, configurazione dei customer gateway, chiavi BGP e MACsec di Direct Connect, user data delle istanze, policy degli endpoint e certificati dei cluster EKS non vengono raccolti. Più controlli indipendenti lo garantiscono (vedi sotto).
- **Nessun invio a terzi.** Lo script parla solo con le API AWS dell'account in cui lo lanci, con le credenziali della tua sessione CloudShell. Il risultato è un file nella tua home di CloudShell: lo scarichi tu e lo cancelli tu.
- **Il simulatore lavora nel browser.** Il file viene letto e convertito nel browser e non viene caricato su alcun server. L'ambiente importato non resta salvato, a meno che tu non scelga «Conserva questo ambiente nel browser».
- **Tutto è leggibile.** È un solo file bash di circa 390 righe, che usa Python 3 con la sola libreria standard. Non c'è niente da installare: AWS CLI e Python 3 sono già presenti in CloudShell.

## Permessi

Lo script usa le credenziali con cui sei entrato in console. Basta un ruolo con permessi di lettura sui servizi di rete: è stato provato con la policy gestita `NetworkAdministrator`, e per il principio del privilegio minimo va bene anche un ruolo di sola lettura.

Quello che il ruolo non può leggere viene saltato e annotato come AccessDenied, senza fermare la raccolta. Il simulatore lo elenca nel resoconto dell'import e, se serve, prepara le query AWS Config per recuperarlo.

## Cosa raccoglie

Di default controlla Irlanda (`eu-west-1`), Milano (`eu-south-1`) e Francoforte (`eu-central-1`). Tiene solo le Regioni con VPC non di default, interfacce di rete, Transit Gateway o VPN. Con `--regions` scegli tu le Regioni.

| Area | Cosa entra nel file | Cosa resta fuori |
|---|---|---|
| Account | ID dell'account | ARN e nome della tua identità |
| VPC e subnet | CIDR, zone di disponibilità, attributi DNS, DHCP option set | — |
| Routing | route table con rotte e associazioni, internet gateway, egress-only, NAT e carrier gateway, peering, prefix list (con le voci di quelle gestite dal cliente) | — |
| Filtri | security group e regole (descrizioni comprese), NACL | — |
| Interfacce e istanze | interfacce di rete con IP privati, IP pubblici e descrizione; delle istanze solo ID, stato, tipo, piattaforma, subnet, IP e interfacce | user data, coppie di chiavi, profili IAM, volumi e qualsiasi contenuto |
| Endpoint | VPC endpoint ed endpoint service | policy degli endpoint |
| Transit Gateway | TGW, attachment, peering, Connect; nell'account proprietario anche le route table con associazioni, propagazioni e rotte | — |
| VPN Site-to-Site | stato, tipo, CIDR, IP esterni e CIDR interni dei tunnel, rotte, stato dei tunnel; customer gateway (IP pubblico, ASN, nome del dispositivo) | pre-shared key, configurazione scaricabile del customer gateway |
| Client VPN | endpoint, reti associate, rotte, regole di autorizzazione | — |
| Direct Connect | connessioni, LAG, virtual interface (VLAN, ASN, indirizzi e stato BGP), Direct Connect gateway con associazioni e prefissi ammessi | chiave di autenticazione BGP, chiavi MACsec |
| Load balancer (ELBv2) | load balancer, attributi, listener, regole, target group, stato dei target | — |
| DNS | zone Route 53 con le VPC associate e i record delle zone private; endpoint, regole e associazioni del Resolver | record delle zone pubbliche (solo con `--public-records`) |
| Network Firewall | nome, VPC, subnet ed endpoint | regole, rule group, policy |
| EKS | nome, stato, endpoint e configurazione di rete del cluster | certificato del cluster, workload |
| Tag | solo `Name` | tutti gli altri tag, salvo quelli indicati con `--tags` |

Il file contiene anche un registro delle chiamate. Per ognuna riporta Regione, servizio, operazione ed esito (riuscita, negata, errore), con il solo codice d'errore e senza ARN né messaggi completi.

Lo script non chiama servizi che custodiscono dati applicativi, log o credenziali (S3, database, Secrets Manager, KMS, IAM, CloudWatch Logs, flow log). Non avvia nemmeno analisi a pagamento.

## Tre controlli contro la fuga di segreti

1. **Selezione dei campi.** Le chiamate che potrebbero restituire dati sensibili (VPN, Direct Connect, istanze, endpoint, Network Firewall, EKS) usano `--query` per chiedere ad AWS solo i campi di rete.
2. **Filtro.** Prima di scrivere il file, lo script cancella comunque ogni campo chiamato `PreSharedKey`, `CustomerGatewayConfiguration`, `authKey`, `macSecKeys`, `UserData`, `PolicyDocument` o `CertificateAuthority`, nelle varie grafie.
3. **Controllo finale.** Se nel risultato resta un campo `PreSharedKey`, `CustomerGatewayConfiguration`, `authKey`, `macSecKeys` o `UserData`, il testo `pre_shared_key` o l'inizio di un certificato o di una chiave (`-----BEGIN`), lo script si ferma con codice di uscita 3 **senza scrivere nessun file**.

## Dove finiscono i dati

- **Durante la raccolta**: in una cartella temporanea `/tmp/apcdl.XXXXXX`, che viene cancellata quando lo script termina.
- **Risultato**: il file `~/apcdl-<account>-<data UTC>.json.gz` nella home di CloudShell. Alla fine lo script stampa il percorso, lo SHA-256 del file e il comando `rm` per cancellarlo. La home di CloudShell è persistente e conserva i file fino a 120 giorni dall'ultima sessione nella Regione: **cancella il file subito dopo averlo scaricato**.
- **Nel simulatore**: il file viene letto nel browser. La pagina si collega in rete solo per due cose. La prima è il caricamento dei caratteri da Google Fonts. La seconda avviene solo se attivi l'assistente LM Studio: le richieste vanno all'indirizzo che configuri tu, di default `127.0.0.1:1234`, cioè il tuo computer. Con «Allega topologia» attivo, a quell'indirizzo viene inviata anche la descrizione della topologia.
- **Condivisione**: gli export JSON, draw.io e Terraform si possono anonimizzare (nomi, ID, account e IP pubblici vengono sostituiti).

Tratta il file come un documento riservato: contiene il piano di indirizzamento, i nomi delle risorse e gli ID degli account della tua rete.

## Cosa vede AWS

Le chiamate sono normali chiamate API di lettura fatte con la tua identità e compaiono in AWS CloudTrail secondo la configurazione dell'account. Negli ambienti con un monitoraggio attivo, molte chiamate `describe` e `list` in poco tempo possono far scattare un avviso di sicurezza, per esempio un finding di Amazon GuardDuty della categoria Discovery. Se serve, avvisa prima chi gestisce la sicurezza.

## Come verificarlo da solo

- Leggi lo script: tutte le chiamate ad AWS passano da `ro()` (cerca `ro ` e `call `). Con `bash apcdl-export.sh --help` vedi le opzioni.
- Confronta l'impronta dello script con quella pubblicata per la versione 1.0:

  ```
  sha256sum apcdl-export.sh
  e15da3781992289ed41bfe59612f13eaa376a1137f4dfe9b9b242b435af0df8e  apcdl-export.sh
  ```

- Prima di scaricarlo, guarda il contenuto del risultato:

  ```
  zcat ~/apcdl-*.json.gz | python3 -m json.tool | less
  zcat ~/apcdl-*.json.gz | grep -ciE 'presharedkey|authkey|userdata|-----BEGIN'   # atteso: 0
  ```

- Codici di uscita: `0` file scritto; `1` opzione sconosciuta, sessione AWS non attiva o nessuna Regione da raccogliere; `2` operazione rifiutata perché non è una lettura; `3` trovata traccia di un segreto, nessun file scritto.

## Limiti ed esclusione di responsabilità

- Il simulatore è un modello. Le tracce approssimano il comportamento di AWS secondo la documentazione pubblica (aggiornata a Dicembre 2026) e possono differire dalla realtà: per decisioni importanti verifica con gli strumenti AWS (per esempio VPC Reachability Analyzer) e con la documentazione ufficiale.
- Gli export Terraform e CloudFormation di un ambiente importato servono come documentazione. Non applicarli sull'ambiente esistente.
- Prima di estrarre la configurazione di un account, verifica che le policy della tua organizzazione lo consentano.
- Il software è fornito «così com'è», senza garanzie di alcun tipo: lo usi sotto la tua responsabilità.
- AP Cloud Design Lab non è affiliato ad Amazon Web Services né approvato da AWS. AWS e i nomi dei servizi citati sono marchi di Amazon.com, Inc. o delle sue affiliate.
