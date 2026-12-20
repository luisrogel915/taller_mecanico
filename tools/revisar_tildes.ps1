# Revisa que no haya tildes/eñes dañadas en lib, test y supabase.
$l = 'A-Za-z\u00E1\u00E9\u00ED\u00F3\u00FA\u00F1\u00C1\u00C9\u00CD\u00D3\u00DA\u00D1'
$preguntaAbre = [string][char]0x00BF   # el signo de apertura de pregunta

$reglas = @(
  @{ Nombre = '? entre letras';           Regex = "[$l]\?[$l]";          SaltarPregunta = $false },
  @{ Nombre = '? al inicio de palabra';   Regex = "[\s'`"(]\?[$l]";      SaltarPregunta = $false },
  @{ Nombre = '? al final de palabra';    Regex = "[$l]\?['`"]";         SaltarPregunta = $true  },
  @{ Nombre = 'caracter de reemplazo';    Regex = '\uFFFD';              SaltarPregunta = $false },
  @{ Nombre = 'mojibake (mala lectura)';  Regex = '\u00C3[\u0080-\u00BF]|\u00C2[\u00A0-\u00BF]'; SaltarPregunta = $false }
)

$archivos = Get-ChildItem -Path lib, test, supabase -Recurse -Include *.dart, *.sql -ErrorAction SilentlyContinue
$problemas = 0

foreach ($a in $archivos) {
  $lineas = [IO.File]::ReadAllLines($a.FullName, [Text.Encoding]::UTF8)
  for ($i = 0; $i -lt $lineas.Length; $i++) {
    $linea = $lineas[$i]
    if ($linea -match 'tildes-ok') { continue }
    foreach ($r in $reglas) {
      if ($r.SaltarPregunta -and $linea.Contains($preguntaAbre)) { continue }
      if ($linea -match $r.Regex) {
        $problemas++
        "{0}:{1} [{2}] {3}" -f $a.FullName.Replace("$PWD\", ''), ($i + 1), $r.Nombre, $linea.Trim()
        break
      }
    }
  }
}

if ($problemas -gt 0) { "`n$problemas linea(s) sospechosa(s)."; exit 1 }
else { 'OK: sin tildes danadas.' }