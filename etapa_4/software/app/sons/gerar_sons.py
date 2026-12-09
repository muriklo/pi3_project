"""Gera os avisos sonoros do celular da pessoa (res/raw/aviso_*.wav).

Desde 09/12/2026 o celular que fica perto de quem usa a pulseira avisa, em voz
alta, que a queda foi detectada e que os contatos estao sendo avisados. O som e
diferente da sirene do responsavel (res/raw/sirene.wav, que sobe e desce sem
parar): aqui sao dois tons alternados, curtos, seguidos da frase falada.

No Android o som de uma notificacao e o do canal, entao cada evento tem o seu
arquivo e o seu canal (lib/dados/alarme.dart).

A voz e a "Microsoft Maria" (pt-BR) do Windows, pelo System.Speech: rode no
Windows, a partir desta pasta ou de qualquer outra:

    python etapa_4/software/app/sons/gerar_sons.py

Para mudar uma frase, edite FRASES e rode de novo.
"""
from __future__ import annotations

import array
import math
import subprocess
import tempfile
import wave
from pathlib import Path

RAW = Path(__file__).resolve().parent.parent / "android" / "app" / "src" / "main" / "res" / "raw"

TAXA = 16000  # Hz: sobra para voz e para os tons, e o APK cresce pouco.
VOZ = "Microsoft Maria Desktop"

ENVIANDO = "Enviando alerta aos seus contatos de emergência."
CANCELAR = "Para cancelar, segure o botão da pulseira por três segundos."
FRASES = {
    "aviso_queda": f"Queda detectada. {ENVIANDO} {CANCELAR}",
    "aviso_panico": f"Botão de emergência acionado. {ENVIANDO} {CANCELAR}",
    "aviso_imobilidade": f"Nenhum movimento detectado. {ENVIANDO} {CANCELAR}",
}

# Sirene de dois tons: agudo e grave alternados, 4 ciclos (~2,8 s).
TOM_AGUDO, TOM_GRAVE = 880.0, 660.0
DURACAO_TOM = 0.35
CICLOS = 4

_PS = r"""
Add-Type -AssemblyName System.Speech
$frases = [IO.File]::ReadAllLines($args[0], [Text.Encoding]::UTF8)
$s = New-Object System.Speech.Synthesis.SpeechSynthesizer
$s.SelectVoice($args[1])
$s.Rate = 0
$s.Volume = 100
$formato = New-Object System.Speech.AudioFormat.SpeechAudioFormatInfo(
    [int]$args[2], [System.Speech.AudioFormat.AudioBitsPerSample]::Sixteen,
    [System.Speech.AudioFormat.AudioChannel]::Mono)
for ($i = 0; $i -lt $frases.Length; $i++) {
    $s.SetOutputToWaveFile((Join-Path $args[3] "$i.wav"), $formato)
    $s.Speak($frases[$i])
}
$s.SetOutputToNull()
"""


def falar(frases: list[str], pasta: Path) -> list[array.array]:
    """Sintetiza cada frase num WAV de 16 bits, mono, na TAXA."""
    lista = pasta / "frases.txt"
    lista.write_text("\n".join(frases), encoding="utf-8")
    script = pasta / "falar.ps1"
    script.write_text(_PS, encoding="utf-8-sig")
    subprocess.run(
        ["powershell", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", str(script),
         str(lista), VOZ, str(TAXA), str(pasta)],
        check=True,
    )
    vozes = []
    for i in range(len(frases)):
        with wave.open(str(pasta / f"{i}.wav")) as w:
            assert (w.getframerate(), w.getsampwidth(), w.getnchannels()) == (TAXA, 2, 1)
            vozes.append(array.array("h", w.readframes(w.getnframes())))
    return vozes


def sirene() -> list[float]:
    """Dois tons com ataque e soltura suaves (sem estalo na troca)."""
    amostras: list[float] = []
    por_tom = int(DURACAO_TOM * TAXA)
    rampa = int(0.015 * TAXA)
    for ciclo in range(CICLOS * 2):
        freq = TOM_AGUDO if ciclo % 2 == 0 else TOM_GRAVE
        for n in range(por_tom):
            t = n / TAXA
            # Um pouco de 3a harmonica: soa mais alto no alto-falante do celular.
            x = math.sin(2 * math.pi * freq * t) + 0.25 * math.sin(2 * math.pi * 3 * freq * t)
            envelope = min(1.0, n / rampa, (por_tom - n) / rampa)
            amostras.append(x * envelope)
    return amostras


def enxugar(fala: list[float], pausa_max: float = 0.35) -> list[float]:
    """Tira o silencio das pontas e encurta as pausas longas entre as frases.

    A voz do Windows para quase 1 s a cada ponto final; com tres frases, o
    aviso passaria de 15 s.
    """
    janela = TAXA // 100  # 10 ms
    blocos = [fala[i:i + janela] for i in range(0, len(fala), janela)]
    falando = [max(abs(x) for x in b) > 0.03 for b in blocos]
    # Margem de 50 ms antes e 120 ms depois: o "s" final e baixo e nao pode cortar.
    inicio = max(0, falando.index(True) - 5)
    fim = min(len(blocos), len(falando) - falando[::-1].index(True) + 12)
    limite = round(pausa_max * 100)
    saida: list[float] = []
    calado = 0
    for bloco, voz in zip(blocos[inicio:fim], falando[inicio:fim]):
        calado = 0 if voz else calado + 1
        if calado <= limite:
            saida.extend(bloco)
    return saida


def normalizar(amostras, pico: float) -> list[float]:
    maior = max(abs(x) for x in amostras) or 1.0
    return [x * pico / maior for x in amostras]


def silencio(segundos: float) -> list[float]:
    return [0.0] * int(segundos * TAXA)


def gravar(nome: str, amostras: list[float]) -> Path:
    destino = RAW / f"{nome}.wav"
    pcm = array.array("h", (max(-32767, min(32767, round(x * 32767))) for x in amostras))
    with wave.open(str(destino), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(TAXA)
        w.writeframes(pcm.tobytes())
    return destino


def main() -> None:
    tons = normalizar(sirene(), 0.70)
    with tempfile.TemporaryDirectory() as tmp:
        vozes = falar(list(FRASES.values()), Path(tmp))
    for nome, voz in zip(FRASES, vozes):
        fala = normalizar(enxugar([x / 32768 for x in voz]), 0.95)
        destino = gravar(nome, tons + silencio(0.3) + fala + silencio(0.3))
        segundos = (len(tons) + len(fala)) / TAXA + 0.6
        print(f"{destino.name}: {segundos:.1f} s, {destino.stat().st_size // 1024} KB")


if __name__ == "__main__":
    main()
