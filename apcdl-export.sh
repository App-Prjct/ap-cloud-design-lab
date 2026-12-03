#!/usr/bin/env bash
# =============================================================================
#  AP Cloud Design Lab · raccolta della configurazione di rete di un account AWS
#  Versione 1.1.1 (v0.8.1) · sola lettura
#
#  Required Notice: Copyright (c) 2026 Antoine Pelonero (https://www.linkedin.com/in/ap83/)
#  Licenza: PolyForm Strict License 1.0.0 (https://polyformproject.org/licenses/strict/1.0.0)
#  Uso gratuito solo per scopi non commerciali; niente modifiche né ridistribuzione.
#  Lanciarlo su un account AWS aziendale o di un cliente è uso professionale e
#  richiede un permesso scritto dell'autore. Puoi sempre leggerlo e verificarlo
#  prima di usarlo. Sintesi in italiano: LICENZA-SINTESI.md
# =============================================================================
#
#  Uso, in AWS CloudShell, nell'account da importare:
#
#    bash apcdl-export.sh                        Irlanda, Milano e Francoforte, solo le Regioni con VPC
#    bash apcdl-export.sh --regions eu-south-1   solo le Regioni indicate (separate da virgola)
#    bash apcdl-export.sh --tags Name,Environment
#                                                oltre a Name, tiene i tag indicati
#    bash apcdl-export.sh --public-records       scarica anche i record delle zone Route 53 pubbliche
#
#  Cosa fa
#    - Chiama solo operazioni describe-*, get-*, list-* e search-* della AWS CLI:
#      ogni chiamata passa dalla funzione ro(), che rifiuta tutto il resto.
#    - Le operazioni non consentite dal tuo ruolo vengono registrate (AccessDenied)
#      senza fermare la raccolta: il simulatore le elenca nel resoconto.
#    - Delle VPN raccoglie le opzioni dei tunnel (algoritmi, timer, inside CIDR) ma
#      mai pre-shared key né ARN del loro secret, né la configurazione del customer
#      gateway; nemmeno chiavi BGP di Direct Connect, chiavi MACsec, user data delle
#      istanze né policy degli endpoint. Un secondo filtro le cancella comunque e
#      un controllo finale blocca il file se ne trova traccia.
#    - Dei tag tiene solo Name (più quelli indicati con --tags).
#    - Scrive un file .json.gz nella home di CloudShell: scaricalo da
#      Actions > Download file, poi cancellalo con il comando stampato alla fine.
#
#  Richiede: AWS CLI e Python 3, già presenti in CloudShell.
# =============================================================================
set -uo pipefail

VERSION="1.1.1"
REGIONS=""
TAGS="Name"
PUBLIC_RECORDS=0
DEFAULT_REGIONS="eu-west-1 eu-south-1 eu-central-1"

usage() { sed -n '6,15p' "$0" | sed 's/^#  \{0,1\}//'; }
while [ $# -gt 0 ]; do
  case "$1" in
    --regions) REGIONS="${2:-}"; shift 2 ;;
    --regions=*) REGIONS="${1#*=}"; shift ;;
    --tags) TAGS="${2:-Name}"; shift 2 ;;
    --tags=*) TAGS="${1#*=}"; shift ;;
    --public-records) PUBLIC_RECORDS=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Opzione sconosciuta: $1" >&2; usage; exit 1 ;;
  esac
done

command -v aws >/dev/null 2>&1 || { echo "Serve la AWS CLI (in CloudShell è già installata)." >&2; exit 1; }
command -v python3 >/dev/null 2>&1 || { echo "Serve Python 3 (in CloudShell è già installato)." >&2; exit 1; }

export AWS_PAGER=""
export AWS_RETRY_MODE="${AWS_RETRY_MODE:-adaptive}"
export AWS_MAX_ATTEMPTS="${AWS_MAX_ATTEMPTS:-10}"

W="$(mktemp -d /tmp/apcdl.XXXXXX)" || exit 1
trap 'rm -rf "$W"' EXIT
CALLS="$W/calls.tsv"
: >"$CALLS"

# -----------------------------------------------------------------------------
#  ro: unica porta verso AWS. Accetta solo operazioni di lettura.
# -----------------------------------------------------------------------------
ro() {
  local svc="$1" op="$2"; shift 2
  case "$op" in
    describe-*|get-*|list-*|search-*) ;;
    *) echo "Operazione rifiutata (non è una lettura): $svc $op" >&2; exit 2 ;;
  esac
  aws "$svc" "$op" "$@"
}

# -----------------------------------------------------------------------------
#  call REGIONE SERVIZIO OPERAZIONE CHIAVE [argomenti...]
#  Salva l'output JSON e registra l'esito (ok, denied, unsupported, error).
#  REGIONE "global" per i servizi globali (Route 53, STS). CHIAVE vuota per le
#  chiamate di elenco, oppure l'ID della risorsa per le chiamate di dettaglio.
# -----------------------------------------------------------------------------
call() {
  local reg="$1" svc="$2" op="$3" key="$4"; shift 4
  local f status code rc
  f="$W/out/$(printf '%s|%s|%s|%s' "$reg" "$svc" "$op" "$key" | sha1sum | cut -c1-20).json"
  mkdir -p "$W/out"
  if [ "$reg" = "global" ]; then
    ro "$svc" "$op" --output json "$@" >"$f" 2>"$W/err.txt"; rc=$?
  else
    ro "$svc" "$op" --region "$reg" --output json "$@" >"$f" 2>"$W/err.txt"; rc=$?
  fi
  code="$(grep -oE '\(([A-Za-z.]+)\)' "$W/err.txt" | head -n1 | tr -d '()')"
  if [ $rc -eq 0 ]; then status="ok"
  elif grep -qiE 'AccessDenied|UnauthorizedOperation|not authorized|AuthorizationError|UnrecognizedClient' "$W/err.txt"; then status="denied"
  elif grep -qiE 'InvalidAction|UnsupportedOperation|not supported|Could not connect|OptInRequired|UnknownOperation|Unknown options|Invalid choice' "$W/err.txt"; then status="unsupported"
  else status="error"
  fi
  [ $rc -eq 0 ] || rm -f "$f"
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$reg" "$svc" "$op" "$key" "$status" "${code:-}" "$(basename "$f")" >>"$CALLS"
  return $rc
}

# file dell'ultima chiamata riuscita per (regione, servizio, operazione, chiave)
outfile() { printf '%s/out/%s.json' "$W" "$(printf '%s|%s|%s|%s' "$1" "$2" "$3" "$4" | sha1sum | cut -c1-20)"; }

# ids FILE PERCORSO: estrae valori da un output JSON (percorso con . e [] come «Vpcs[].VpcId»)
ids() {
  [ -s "$1" ] || return 0
  python3 - "$1" "$2" <<'PY'
import json, sys
data = json.load(open(sys.argv[1]))
cur = [data]
for part in sys.argv[2].split('.'):
    nxt = []
    flat = part.endswith('[]'); key = part[:-2] if flat else part
    for c in cur:
        v = c.get(key) if isinstance(c, dict) and key else c
        if v is None: continue
        if flat and isinstance(v, list): nxt.extend(v)
        else: nxt.append(v)
    cur = nxt
for v in cur:
    if isinstance(v, (str, int)) and str(v): print(v)
PY
}

# righe "ID<TAB>VALORE" per decidere su quali risorse chiamare i dettagli
pairs() {
  [ -s "$1" ] || return 0
  python3 - "$1" "$2" "$3" "$4" <<'PY'
import json, sys
data = json.load(open(sys.argv[1]))
for it in data.get(sys.argv[2], []) or []:
    a, b = it.get(sys.argv[3]), it.get(sys.argv[4])
    if a: print(f"{a}\t{b if b is not None else ''}")
PY
}

echo "AP Cloud Design Lab · raccolta di sola lettura (versione $VERSION)"

# -----------------------------------------------------------------------------
#  Account e Regioni
# -----------------------------------------------------------------------------
ACCOUNT="$(ro sts get-caller-identity --query Account --output text 2>/dev/null)"
if [ -z "$ACCOUNT" ]; then echo "Impossibile leggere l'account: la sessione AWS non è attiva." >&2; exit 1; fi
echo "Account: $ACCOUNT"

AUTO=1
if [ -n "$REGIONS" ]; then AUTO=0; REGION_LIST="$(echo "$REGIONS" | tr ',' ' ')"; else REGION_LIST="$DEFAULT_REGIONS"; fi

SELECTED=""
for R in $REGION_LIST; do
  if ! call "$R" ec2 describe-vpcs ""; then
    echo "  $R: Regione non raggiungibile o non abilitata, salto."
    continue
  fi
  if [ $AUTO -eq 1 ]; then
    nondef="$(python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print(sum(1 for v in d.get("Vpcs",[]) if not v.get("IsDefault")))' "$(outfile "$R" ec2 describe-vpcs "")" 2>/dev/null || echo 0)"
    enis="$(ro ec2 describe-network-interfaces --region "$R" --max-items 1 --query 'length(NetworkInterfaces)' --output text 2>/dev/null || echo 0)"
    tgws="$(ro ec2 describe-transit-gateways --region "$R" --query 'length(TransitGateways)' --output text 2>/dev/null || echo 0)"
    vpns="$(ro ec2 describe-vpn-connections --region "$R" --query 'length(VpnConnections)' --output text 2>/dev/null || echo 0)"
    if [ "${nondef:-0}" = "0" ] && [ "${enis:-0}" = "0" ] && [ "${tgws:-0}" = "0" ] && [ "${vpns:-0}" = "0" ]; then
      echo "  $R: nessuna VPC in uso, salto."
      printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$R" "-" "region" "" "skipped" "" "" >>"$CALLS"
      continue
    fi
  fi
  SELECTED="$SELECTED $R"
done
SELECTED="$(echo "$SELECTED" | xargs)"
if [ -z "$SELECTED" ]; then echo "Nessuna Regione da raccogliere." >&2; exit 1; fi
echo "Regioni: $SELECTED"

# -----------------------------------------------------------------------------
#  Raccolta per Regione
# -----------------------------------------------------------------------------
FIRST=""
for R in $SELECTED; do
  echo "  $R: raccolta in corso…"
  [ -z "$FIRST" ] && FIRST="$R"

  # --- VPC, subnet, instradamento, filtri, interfacce ---
  for op in describe-subnets describe-route-tables describe-internet-gateways describe-egress-only-internet-gateways \
            describe-nat-gateways describe-carrier-gateways describe-network-acls describe-security-groups \
            describe-security-group-rules describe-network-interfaces describe-addresses describe-vpc-peering-connections \
            describe-vpc-endpoint-service-configurations describe-prefix-lists describe-managed-prefix-lists \
            describe-dhcp-options describe-vpn-gateways describe-customer-gateways; do
    call "$R" ec2 "$op" "" >/dev/null || true
  done
  call "$R" ec2 describe-availability-zones "" --all-availability-zones || true
  # endpoint senza la policy (fuori perimetro)
  call "$R" ec2 describe-vpc-endpoints "" --query 'VpcEndpoints[].{VpcEndpointId:VpcEndpointId,VpcEndpointType:VpcEndpointType,VpcId:VpcId,ServiceName:ServiceName,State:State,RouteTableIds:RouteTableIds,SubnetIds:SubnetIds,Groups:Groups,PrivateDnsEnabled:PrivateDnsEnabled,NetworkInterfaceIds:NetworkInterfaceIds,DnsEntries:DnsEntries,IpAddressType:IpAddressType,OwnerId:OwnerId,ServiceNetworkArn:ServiceNetworkArn,ResourceConfigurationArn:ResourceConfigurationArn,Tags:Tags}' || true
  # istanze: solo i campi di rete (niente user data, chiavi, IAM)
  call "$R" ec2 describe-instances "" --query 'Reservations[].Instances[].{InstanceId:InstanceId,State:State.Name,InstanceType:InstanceType,Platform:Platform,PlatformDetails:PlatformDetails,VpcId:VpcId,SubnetId:SubnetId,AvailabilityZone:Placement.AvailabilityZone,PrivateIpAddress:PrivateIpAddress,PublicIpAddress:PublicIpAddress,SourceDestCheck:SourceDestCheck,NetworkInterfaces:NetworkInterfaces[].{NetworkInterfaceId:NetworkInterfaceId,DeviceIndex:Attachment.DeviceIndex,NetworkCardIndex:Attachment.NetworkCardIndex},Tags:Tags}' || true
  # VPN: solo campi scelti uno per uno (opzioni dei tunnel comprese); mai la configurazione del
  # customer gateway, la pre-shared key o l'ARN del suo secret
  call "$R" ec2 describe-vpn-connections "" --query 'VpnConnections[].{VpnConnectionId:VpnConnectionId,State:State,Type:Type,Category:Category,CustomerGatewayId:CustomerGatewayId,VpnGatewayId:VpnGatewayId,TransitGatewayId:TransitGatewayId,CoreNetworkArn:CoreNetworkArn,GatewayAssociationState:GatewayAssociationState,StaticRoutesOnly:Options.StaticRoutesOnly,LocalIpv4NetworkCidr:Options.LocalIpv4NetworkCidr,RemoteIpv4NetworkCidr:Options.RemoteIpv4NetworkCidr,TunnelInsideIpVersion:Options.TunnelInsideIpVersion,OutsideIpAddressType:Options.OutsideIpAddressType,TransportTransitGatewayAttachmentId:Options.TransportTransitGatewayAttachmentId,EnableAcceleration:Options.EnableAcceleration,TunnelBandwidth:Options.TunnelBandwidth,VpnConcentratorId:VpnConcentratorId,Tunnels:Options.TunnelOptions[].{OutsideIpAddress:OutsideIpAddress,TunnelInsideCidr:TunnelInsideCidr,TunnelInsideIpv6Cidr:TunnelInsideIpv6Cidr,Phase1LifetimeSeconds:Phase1LifetimeSeconds,Phase2LifetimeSeconds:Phase2LifetimeSeconds,RekeyMarginTimeSeconds:RekeyMarginTimeSeconds,RekeyFuzzPercentage:RekeyFuzzPercentage,ReplayWindowSize:ReplayWindowSize,DpdTimeoutSeconds:DpdTimeoutSeconds,DpdTimeoutAction:DpdTimeoutAction,StartupAction:StartupAction,EnableTunnelLifecycleControl:EnableTunnelLifecycleControl,IkeVersions:IkeVersions[].Value,Phase1EncryptionAlgorithms:Phase1EncryptionAlgorithms[].Value,Phase1IntegrityAlgorithms:Phase1IntegrityAlgorithms[].Value,Phase1DHGroupNumbers:Phase1DHGroupNumbers[].Value,Phase2EncryptionAlgorithms:Phase2EncryptionAlgorithms[].Value,Phase2IntegrityAlgorithms:Phase2IntegrityAlgorithms[].Value,Phase2DHGroupNumbers:Phase2DHGroupNumbers[].Value,LogEnabled:LogOptions.CloudWatchLogOptions.LogEnabled},Routes:Routes,VgwTelemetry:VgwTelemetry,Tags:Tags}' || true

  # attributi DNS di ogni VPC
  for v in $(ids "$(outfile "$R" ec2 describe-vpcs "")" 'Vpcs[].VpcId'); do
    call "$R" ec2 describe-vpc-attribute "$v:enableDnsSupport" --vpc-id "$v" --attribute enableDnsSupport || true
    call "$R" ec2 describe-vpc-attribute "$v:enableDnsHostnames" --vpc-id "$v" --attribute enableDnsHostnames || true
  done
  # voci delle prefix list del cliente (quelle gestite da AWS sono in describe-prefix-lists)
  while IFS=$'\t' read -r pl owner; do
    [ -n "$pl" ] && [ "$owner" != "AWS" ] && { call "$R" ec2 get-managed-prefix-list-entries "$pl" --prefix-list-id "$pl" || true; }
  done < <(pairs "$(outfile "$R" ec2 describe-managed-prefix-lists "")" PrefixLists PrefixListId OwnerId)

  # --- Transit Gateway ---
  for op in describe-transit-gateways describe-transit-gateway-attachments describe-transit-gateway-vpc-attachments \
            describe-transit-gateway-peering-attachments describe-transit-gateway-route-tables \
            describe-transit-gateway-connects describe-transit-gateway-connect-peers; do
    call "$R" ec2 "$op" "" || true
  done
  for rt in $(ids "$(outfile "$R" ec2 describe-transit-gateway-route-tables "")" 'TransitGatewayRouteTables[].TransitGatewayRouteTableId'); do
    call "$R" ec2 get-transit-gateway-route-table-associations "$rt" --transit-gateway-route-table-id "$rt" || true
    call "$R" ec2 get-transit-gateway-route-table-propagations "$rt" --transit-gateway-route-table-id "$rt" || true
    call "$R" ec2 search-transit-gateway-routes "$rt:static" --transit-gateway-route-table-id "$rt" --filters Name=type,Values=static || true
    call "$R" ec2 search-transit-gateway-routes "$rt:propagated" --transit-gateway-route-table-id "$rt" --filters Name=type,Values=propagated || true
  done

  # --- Client VPN ---
  if call "$R" ec2 describe-client-vpn-endpoints ""; then
    for c in $(ids "$(outfile "$R" ec2 describe-client-vpn-endpoints "")" 'ClientVpnEndpoints[].ClientVpnEndpointId'); do
      call "$R" ec2 describe-client-vpn-target-networks "$c" --client-vpn-endpoint-id "$c" || true
      call "$R" ec2 describe-client-vpn-routes "$c" --client-vpn-endpoint-id "$c" || true
      call "$R" ec2 describe-client-vpn-authorization-rules "$c" --client-vpn-endpoint-id "$c" || true
    done
  fi

  # --- Load balancer (ALB, NLB, GWLB) ---
  if call "$R" elbv2 describe-load-balancers ""; then
    while IFS=$'\t' read -r lb typ; do
      [ -n "$lb" ] || continue
      call "$R" elbv2 describe-load-balancer-attributes "$lb" --load-balancer-arn "$lb" || true
      if call "$R" elbv2 describe-listeners "$lb" --load-balancer-arn "$lb"; then
        if [ "$typ" = "application" ]; then
          for l in $(ids "$(outfile "$R" elbv2 describe-listeners "$lb")" 'Listeners[].ListenerArn'); do
            call "$R" elbv2 describe-rules "$l" --listener-arn "$l" || true
          done
        fi
      fi
    done < <(pairs "$(outfile "$R" elbv2 describe-load-balancers "")" LoadBalancers LoadBalancerArn Type)
    if call "$R" elbv2 describe-target-groups ""; then
      for tg in $(ids "$(outfile "$R" elbv2 describe-target-groups "")" 'TargetGroups[].TargetGroupArn'); do
        call "$R" elbv2 describe-target-health "$tg" --target-group-arn "$tg" || true
        call "$R" elbv2 describe-target-group-attributes "$tg" --target-group-arn "$tg" || true
      done
    fi
  fi

  # --- Direct Connect (connessioni, LAG e VIF della Regione; chiavi BGP escluse) ---
  call "$R" directconnect describe-connections "" --query 'connections[].{connectionId:connectionId,connectionName:connectionName,connectionState:connectionState,location:location,bandwidth:bandwidth,lagId:lagId,partnerName:partnerName,ownerAccount:ownerAccount,region:region,jumboFrameCapable:jumboFrameCapable,tags:tags}' || true
  call "$R" directconnect describe-lags "" --query 'lags[].{lagId:lagId,lagName:lagName,lagState:lagState,location:location,numberOfConnections:numberOfConnections,minimumLinks:minimumLinks,connectionsBandwidth:connectionsBandwidth,connections:connections[].{connectionId:connectionId,connectionState:connectionState},ownerAccount:ownerAccount,tags:tags}' || true
  call "$R" directconnect describe-virtual-interfaces "" --query 'virtualInterfaces[].{virtualInterfaceId:virtualInterfaceId,virtualInterfaceName:virtualInterfaceName,virtualInterfaceType:virtualInterfaceType,virtualInterfaceState:virtualInterfaceState,ownerAccount:ownerAccount,connectionId:connectionId,location:location,region:region,vlan:vlan,asn:asn,asnLong:asnLong,amazonSideAsn:amazonSideAsn,amazonAddress:amazonAddress,customerAddress:customerAddress,addressFamily:addressFamily,mtu:mtu,jumboFrameCapable:jumboFrameCapable,virtualGatewayId:virtualGatewayId,directConnectGatewayId:directConnectGatewayId,siteLinkEnabled:siteLinkEnabled,routeFilterPrefixes:routeFilterPrefixes,bgpPeers:bgpPeers[].{bgpPeerId:bgpPeerId,asn:asn,asnLong:asnLong,addressFamily:addressFamily,amazonAddress:amazonAddress,customerAddress:customerAddress,bgpPeerState:bgpPeerState,bgpStatus:bgpStatus},tags:tags}' || true

  # --- Route 53 Resolver ---
  if call "$R" route53resolver list-resolver-endpoints ""; then
    for e in $(ids "$(outfile "$R" route53resolver list-resolver-endpoints "")" 'ResolverEndpoints[].Id'); do
      call "$R" route53resolver list-resolver-endpoint-ip-addresses "$e" --resolver-endpoint-id "$e" || true
    done
  fi
  call "$R" route53resolver list-resolver-rules "" || true
  call "$R" route53resolver list-resolver-rule-associations "" || true

  # --- Network Firewall (solo come hop: endpoint per AZ) ---
  if call "$R" network-firewall list-firewalls ""; then
    for fw in $(ids "$(outfile "$R" network-firewall list-firewalls "")" 'Firewalls[].FirewallArn'); do
      call "$R" network-firewall describe-firewall "$fw" --firewall-arn "$fw" --query '{Firewall:{FirewallName:Firewall.FirewallName,FirewallArn:Firewall.FirewallArn,VpcId:Firewall.VpcId,SubnetMappings:Firewall.SubnetMappings,TransitGatewayId:Firewall.TransitGatewayId},FirewallStatus:{Status:FirewallStatus.Status,SyncStates:FirewallStatus.SyncStates}}' || true
    done
  fi

  # --- EKS (solo rete della VPC) ---
  if call "$R" eks list-clusters ""; then
    for c in $(ids "$(outfile "$R" eks list-clusters "")" 'clusters[]'); do
      call "$R" eks describe-cluster "$c" --name "$c" --query 'cluster.{name:name,arn:arn,status:status,endpoint:endpoint,resourcesVpcConfig:resourcesVpcConfig,kubernetesNetworkConfig:kubernetesNetworkConfig}' || true
    done
  fi
done

# --- Direct Connect gateway (globali: una sola volta) ---
if [ -n "$FIRST" ] && call global directconnect describe-direct-connect-gateways "" --region "$FIRST"; then
  for g in $(ids "$(outfile global directconnect describe-direct-connect-gateways "")" 'directConnectGateways[].directConnectGatewayId'); do
    call global directconnect describe-direct-connect-gateway-associations "$g" --region "$FIRST" --direct-connect-gateway-id "$g" || true
    call global directconnect describe-direct-connect-gateway-attachments "$g" --region "$FIRST" --direct-connect-gateway-id "$g" || true
  done
fi

# --- Route 53 (globale): zone, VPC associate, record delle zone private ---
if call global route53 list-hosted-zones ""; then
  while IFS=$'\t' read -r z priv; do
    [ -n "$z" ] || continue
    call global route53 get-hosted-zone "$z" --id "$z" || true
    if [ "$priv" = "True" ] || [ "$priv" = "true" ] || [ $PUBLIC_RECORDS -eq 1 ]; then
      call global route53 list-resource-record-sets "$z" --hosted-zone-id "$z" || true
    fi
  done < <(python3 -c 'import json,sys
d=json.load(open(sys.argv[1]))
for z in d.get("HostedZones",[]): print(z["Id"]+"\t"+str((z.get("Config") or {}).get("PrivateZone",False)))' "$(outfile global route53 list-hosted-zones "")")
fi

# -----------------------------------------------------------------------------
#  Assemblaggio: un solo file, tag ridotti, segreti esclusi e controllo finale
# -----------------------------------------------------------------------------
STAMP="$(date -u +%Y%m%d-%H%M)"
OUT="$HOME/apcdl-$ACCOUNT-$STAMP.json.gz"
CLI_VERSION="$(aws --version 2>&1 | head -n1)"

python3 - "$W" "$CALLS" "$OUT" "$ACCOUNT" "$SELECTED" "$TAGS" "$VERSION" "$CLI_VERSION" "$PUBLIC_RECORDS" <<'PY'
import gzip, json, os, re, sys, datetime
W, CALLS, OUT, ACCOUNT, REGIONS, TAGS, VERSION, CLI, PUBREC = sys.argv[1:10]
keep_tags = {t.strip() for t in TAGS.split(',') if t.strip()} | {'Name'}
SECRET = re.compile(r'^(PreSharedKey|PreSharedKeyArn|CustomerGatewayConfiguration|authKey|AuthKey|macSecKeys|MacSecKeys|UserData|PolicyDocument|CertificateAuthority|certificateAuthority)$')
removed = 0

def clean(o):
    global removed
    if isinstance(o, dict):
        out = {}
        for k, v in o.items():
            if SECRET.match(k):
                removed += 1; continue
            if k in ('Tags', 'tags', 'TagSet', 'TagList') and isinstance(v, list):
                out[k] = [t for t in v if isinstance(t, dict) and (t.get('Key') or t.get('key')) in keep_tags]
                continue
            out[k] = clean(v)
        return out
    if isinstance(o, list):
        return [clean(x) for x in o]
    return o

data, calls = {}, []
for line in open(CALLS, encoding='utf-8'):
    reg, svc, op, key, status, code, fname = (line.rstrip('\n').split('\t') + [''] * 7)[:7]
    calls.append({'region': reg, 'svc': svc, 'op': op, 'key': key, 'status': status, 'code': code})
    if status != 'ok' or not fname: continue
    if reg != 'global' and reg not in REGIONS.split(): continue
    path = os.path.join(W, 'out', fname)
    if not os.path.exists(path): continue
    try:
        txt = open(path, encoding='utf-8').read().strip()
        val = json.loads(txt) if txt else None
    except Exception:
        calls[-1]['status'] = 'error'; calls[-1]['code'] = 'InvalidJSON'; continue
    slot = data.setdefault(reg, {}).setdefault(svc, {})
    if key: slot.setdefault(op, {})[key] = clean(val)
    else: slot[op] = clean(val)

bundle = {
    'format': 'apcdl-aws-export', 'version': 1,
    'created': datetime.datetime.now(datetime.timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ'),
    'account': ACCOUNT, 'regions': REGIONS.split(),
    'options': {'tags': sorted(keep_tags), 'publicRecords': PUBREC == '1'},
    'tool': {'script': VERSION, 'cli': CLI},
    'calls': calls, 'data': data
}
text = json.dumps(bundle, separators=(',', ':'))
# controllo finale: nessuna traccia di segreti
for pat in (r'"PreSharedKey"', r'"PreSharedKeyArn"', r'"CustomerGatewayConfiguration"', r'"authKey"', r'pre_shared_key', r'-----BEGIN', r'"UserData"', r'"macSecKeys"'):
    if re.search(pat, text, re.I):
        print(f'ERRORE: il file conterrebbe un dato riservato ({pat}): nessun file scritto.', file=sys.stderr)
        sys.exit(3)
with gzip.open(OUT, 'wt', encoding='utf-8') as f:
    f.write(text)
ok = sum(1 for c in calls if c['status'] == 'ok')
den = sorted({f"{c['svc']} {c['op']}" for c in calls if c['status'] == 'denied'})
err = sorted({f"{c['svc']} {c['op']} ({c['code'] or 'errore'})" for c in calls if c['status'] == 'error'})
def count(op_path):
    n = 0
    for reg in data.values():
        cur = reg
        for k in op_path: cur = cur.get(k, {}) if isinstance(cur, dict) else {}
        if isinstance(cur, list): n += len(cur)
    return n
print('')
print(f"Chiamate riuscite: {ok}; negate dal ruolo: {len(den)}; con errore: {len(err)}.")
print(f"VPC: {count(['ec2','describe-vpcs','Vpcs'])} · subnet: {count(['ec2','describe-subnets','Subnets'])} · interfacce: {count(['ec2','describe-network-interfaces','NetworkInterfaces'])} · TGW: {count(['ec2','describe-transit-gateways','TransitGateways'])} · VPN: {count(['ec2','describe-vpn-connections'])}")
if den: print('Negate (le recupera, se serve, una query AWS Config dal simulatore):\n  ' + '\n  '.join(den))
if err: print('Con errore:\n  ' + '\n  '.join(err))
if removed: print(f'Campi riservati scartati dal filtro: {removed}.')
PY
rc=$?
if [ $rc -ne 0 ]; then rm -f "$OUT"; echo "Raccolta interrotta." >&2; exit $rc; fi

SIZE="$(du -h "$OUT" | cut -f1)"
SUM="$(sha256sum "$OUT" | cut -d' ' -f1)"
echo ""
echo "File pronto: $OUT ($SIZE)"
echo "SHA-256: $SUM"
echo ""
echo "1. Scaricalo da Actions > Download file, indicando: $OUT"
echo "2. Caricalo nel simulatore con «Importa da AWS»."
echo "3. Poi cancellalo da CloudShell:  rm \"$OUT\""
