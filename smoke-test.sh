#!/bin/sh
# Prüft eine laufende Test-Instanz: UI, Mandant mycompany, Initialisierung.
set -eu

BASE=${1:-http://localhost:8080}
USER=${EXIST_USER:-admin}
PASS=${EXIST_PASSWORD:-docman}

fetch() {
	curl -fsS -u "$USER:$PASS" "$1"
}

code=000
i=0
while [ "$i" -lt 90 ]; do
	code=$(curl -s -o /dev/null -w '%{http_code}' -u "$USER:$PASS" "$BASE/exist/apps/docman/webapp/index.html" || true)
	if [ "$code" = "200" ]; then
		break
	fi
	i=$((i + 1))
	sleep 5
done
if [ "$code" != "200" ]; then
	echo "smoke: index.html nicht erreichbar, letzter Status $code" >&2
	exit 1
fi

html=$(fetch "$BASE/exist/apps/docman/webapp/index.html")
echo "$html" | grep -q '/exist/apps/docman/webapp/static/' || {
	echo "smoke: static-Pfad fehlt in index.html" >&2
	exit 1
}

tenants=$(fetch "$BASE/exist/restxq/docman/xml/tenants")
echo "$tenants" | grep -q 'mycompany' || {
	echo "smoke: mycompany fehlt" >&2
	exit 1
}
echo "$tenants" | grep -q 'MyCompany' || {
	echo "smoke: MyCompany fehlt" >&2
	exit 1
}

tenant=$(fetch "$BASE/exist/rest/db/apps/docman/data/test/tenant.dm.xml")
echo "$tenant" | grep -q 'id="mycompany"' || {
	echo "smoke: tenant.dm.xml ist nicht der Testmandant" >&2
	exit 1
}

query=$(curl -fsS -u "$USER:$PASS" --get \
	--data-urlencode "_query=concat(if (sm:group-exists('docman')) then 'docman ' else '', if (sm:group-exists('test')) then 'test ' else '', if (sm:list-users() = 'bix-accounting') then 'bix-accounting' else '')" \
	"$BASE/exist/rest/db")
echo "$query" | grep -q 'docman test bix-accounting' || {
	echo "smoke: Initialisierung unvollständig: $query" >&2
	exit 1
}

# Auth: Basic → opaque token; auth endpoint; logout revoke
auth_code=$(curl -s -o /dev/null -w '%{http_code}' "$BASE/exist/restxq/docman/xml/access/auth" || true)
if [ "$auth_code" != "401" ]; then
	echo "smoke: /access/auth ohne Credentials sollte 401 sein, war $auth_code" >&2
	exit 1
fi

login_xml=$(curl -fsS -u "$USER:$PASS" "$BASE/exist/restxq/docman/xml/access/login")
echo "$login_xml" | grep -q '<Status>SUCCESS</Status>' || {
	echo "smoke: login ohne SUCCESS" >&2
	exit 1
}
token=$(printf '%s' "$login_xml" | sed -n 's/.*<Token>\([^<]*\)<\/Token>.*/\1/p' | head -1)
if [ -z "$token" ] || [ "$token" = "abc" ]; then
	echo "smoke: kein API-Token im Login-Response" >&2
	exit 1
fi

bearer_code=$(curl -s -o /dev/null -w '%{http_code}' \
	-H "Authorization: Bearer $token" \
	"$BASE/exist/restxq/docman/xml/access/auth" || true)
if [ "$bearer_code" != "204" ] && [ "$bearer_code" != "200" ]; then
	echo "smoke: Bearer /access/auth erwartet 204, war $bearer_code" >&2
	exit 1
fi

logout_code=$(curl -s -o /dev/null -w '%{http_code}' \
	-X POST \
	-H "Authorization: Bearer $token" \
	"$BASE/exist/restxq/docman/xml/access/logout" || true)
if [ "$logout_code" != "204" ] && [ "$logout_code" != "200" ]; then
	echo "smoke: logout erwartet 204, war $logout_code" >&2
	exit 1
fi

revoked_code=$(curl -s -o /dev/null -w '%{http_code}' \
	-H "Authorization: Bearer $token" \
	"$BASE/exist/restxq/docman/xml/access/auth" || true)
if [ "$revoked_code" != "401" ]; then
	echo "smoke: Token nach logout sollte 401 sein, war $revoked_code" >&2
	exit 1
fi

echo "smoke: ok"
