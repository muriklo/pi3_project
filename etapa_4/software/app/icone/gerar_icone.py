"""Gera o icone do SysCare para o Android a partir de uma unica geometria.

Desenho: escudo branco (seguranca) com a linha de batimento (saude) sobre o
verde-petroleo do tema do app (0xFF0E6B5C, o mesmo de lib/apresentacao/tema.dart).

Saidas, todas relativas a pasta do app (etapa_4/software/app):
  - icone adaptativo (Android 8+): drawable/ic_launcher_foreground.xml,
    values/ic_launcher_background.xml e mipmap-anydpi-v26/ic_launcher.xml;
  - PNG para Android 7 (mipmap-*/ic_launcher.png);
  - icone da barra de notificacao, branco e vazado: drawable/ic_notificacao.xml;
  - icone/icone.svg e icone/icone_1024.png, para documentacao;
  - icone/logo_app.png, o logo da tela de entrada (asset do Flutter).

Uso (precisa do Pillow):
    python icone/gerar_icone.py [pasta_de_previas]
"""
from __future__ import annotations

import sys
from pathlib import Path

from PIL import Image, ImageDraw

APP = Path(__file__).resolve().parent.parent
RES = APP / "android" / "app" / "src" / "main" / "res"

FUNDO = "#0E6B5C"
BRANCO = "#FFFFFF"

# Geometria no quadro de 108 x 108 dp do icone adaptativo. O lancador mostra
# so o centro (72 dp) e recorta em circulo ou squircle: o desenho fica dentro
# do circulo de 66 dp da zona segura.
ESCUDO = [  # (ponto inicial) e curvas cubicas (c1, c2, fim), com retas no meio
    ("M", (54, 27)),
    ("C", (61, 31), (69, 33), (77, 34)),
    ("L", (77, 52)),
    ("C", (77, 66), (67, 76), (54, 82)),
    ("C", (41, 76), (31, 66), (31, 52)),
    ("L", (31, 34)),
    ("C", (39, 33), (47, 31), (54, 27)),
]
PULSO = [(36, 56), (44, 56), (48, 47), (53, 65), (58, 42), (62, 56), (72, 56)]
LARGURA_PULSO = 5.0

# No icone do lancador o desenho e reduzido em torno do centro: o lancador do
# Pixel amplia o icone e, em tamanho cheio, o escudo encostava na borda.
K_ICONE = 0.8
D_ICONE = 54 * (1 - K_ICONE)


def _fmt(v: float) -> str:
    return f"{v:.2f}".rstrip("0").rstrip(".")


def caminho_escudo(escala: float = 1.0, dx: float = 0.0, dy: float = 0.0) -> str:
    def p(pt):
        return f"{_fmt(pt[0] * escala + dx)},{_fmt(pt[1] * escala + dy)}"

    partes = []
    for cmd, *pts in ESCUDO:
        partes.append(cmd + " ".join(p(pt) for pt in pts))
    return " ".join(partes) + " Z"


def caminho_pulso(escala: float = 1.0, dx: float = 0.0, dy: float = 0.0) -> str:
    pts = [f"{_fmt(x * escala + dx)},{_fmt(y * escala + dy)}" for x, y in PULSO]
    return "M" + " L".join(pts)


def poligono_escudo(escala: float, passos: int = 48) -> list[tuple[float, float]]:
    """O escudo como poligono, amostrando as curvas, para desenhar no Pillow."""
    pts: list[tuple[float, float]] = []
    atual = (0.0, 0.0)
    for cmd, *ctrl in ESCUDO:
        if cmd in ("M", "L"):
            atual = ctrl[0]
            pts.append(atual)
            continue
        (x0, y0), (x1, y1), (x2, y2), (x3, y3) = atual, *ctrl
        for i in range(1, passos + 1):
            t = i / passos
            u = 1 - t
            pts.append((
                u**3 * x0 + 3 * u * u * t * x1 + 3 * u * t * t * x2 + t**3 * x3,
                u**3 * y0 + 3 * u * u * t * y1 + 3 * u * t * t * y2 + t**3 * y3,
            ))
        atual = ctrl[-1]
    return [(x * escala, y * escala) for x, y in pts]


def desenhar(lado: int, recorte: str = "quadrado", super_amostra: int = 4) -> Image.Image:
    """Icone completo (fundo + escudo + pulso) com o quadro inteiro de 108 dp
    reduzido ao centro de 72 dp, como o lancador mostra."""
    s = lado * super_amostra
    escala = s / 72  # 72 dp visiveis viram o lado inteiro
    deslocamento = -18 * escala  # o centro de 72 dp comeca em 18 dp
    img = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)

    if recorte == "circulo":
        d.ellipse((0, 0, s - 1, s - 1), fill=FUNDO)
    else:  # quadrado de cantos arredondados, como os icones antigos do Android
        d.rounded_rectangle((0, 0, s - 1, s - 1), radius=int(s * 0.22), fill=FUNDO)

    def ponto(x: float, y: float) -> tuple[float, float]:
        return ((x * K_ICONE + D_ICONE) * escala + deslocamento, (y * K_ICONE + D_ICONE) * escala + deslocamento)

    d.polygon([ponto(x, y) for x, y in poligono_escudo(1.0)], fill=BRANCO)

    pulso = [ponto(x, y) for x, y in PULSO]
    largura = LARGURA_PULSO * K_ICONE * escala
    d.line(pulso, fill=FUNDO, width=round(largura), joint="curve")
    for x, y in (pulso[0], pulso[-1]):  # pontas redondas
        r = largura / 2
        d.ellipse((x - r, y - r, x + r, y + r), fill=FUNDO)
    return img.resize((lado, lado), Image.LANCZOS)


def escrever(caminho: Path, texto: str) -> None:
    caminho.parent.mkdir(parents=True, exist_ok=True)
    caminho.write_text(texto, encoding="utf-8", newline="\n")
    print("gerado", caminho.relative_to(APP))


def main() -> None:
    escrever(RES / "values" / "ic_launcher_background.xml", f"""<?xml version="1.0" encoding="utf-8"?>
<!-- Gerado por icone/gerar_icone.py: verde-petroleo do tema do app. -->
<resources>
    <color name="ic_launcher_background">{FUNDO}</color>
</resources>
""")
    escrever(RES / "drawable" / "ic_launcher_foreground.xml", f"""<?xml version="1.0" encoding="utf-8"?>
<!-- Gerado por icone/gerar_icone.py: escudo com a linha de batimento. -->
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="108dp"
    android:height="108dp"
    android:viewportWidth="108"
    android:viewportHeight="108">
    <path
        android:fillColor="{BRANCO}"
        android:pathData="{caminho_escudo(K_ICONE, D_ICONE, D_ICONE)}" />
    <path
        android:strokeColor="{FUNDO}"
        android:strokeWidth="{_fmt(LARGURA_PULSO * K_ICONE)}"
        android:strokeLineCap="round"
        android:strokeLineJoin="round"
        android:pathData="{caminho_pulso(K_ICONE, D_ICONE, D_ICONE)}" />
</vector>
""")
    escrever(RES / "mipmap-anydpi-v26" / "ic_launcher.xml", """<?xml version="1.0" encoding="utf-8"?>
<!-- Gerado por icone/gerar_icone.py. -->
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/ic_launcher_background" />
    <foreground android:drawable="@drawable/ic_launcher_foreground" />
</adaptive-icon>
""")

    # Barra de notificacao: so o contorno do escudo e o pulso, em branco. O
    # Android usa apenas a transparencia, entao o desenho precisa ser vazado.
    escala_n = 20 / 55  # 55 dp de altura do escudo viram 20 dp
    dx_n = 12 - 54 * escala_n
    dy_n = 12 - 54.5 * escala_n
    escrever(RES / "drawable" / "ic_notificacao.xml", f"""<?xml version="1.0" encoding="utf-8"?>
<!-- Gerado por icone/gerar_icone.py: icone pequeno das notificacoes. -->
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp"
    android:height="24dp"
    android:viewportWidth="24"
    android:viewportHeight="24">
    <path
        android:strokeColor="{BRANCO}"
        android:strokeWidth="1.8"
        android:strokeLineJoin="round"
        android:pathData="{caminho_escudo(escala_n, dx_n, dy_n)}" />
    <path
        android:strokeColor="{BRANCO}"
        android:strokeWidth="1.8"
        android:strokeLineCap="round"
        android:strokeLineJoin="round"
        android:pathData="{caminho_pulso(escala_n, dx_n, dy_n)}" />
</vector>
""")

    # Android 7 (API 24 e 25) nao tem icone adaptativo: PNG por densidade.
    for pasta, lado in (("mdpi", 48), ("hdpi", 72), ("xhdpi", 96), ("xxhdpi", 144), ("xxxhdpi", 192)):
        destino = RES / f"mipmap-{pasta}" / "ic_launcher.png"
        desenhar(lado).save(destino)
        print("gerado", destino.relative_to(APP))

    pasta_icone = Path(__file__).resolve().parent
    escrever(pasta_icone / "icone.svg", f"""<svg xmlns="http://www.w3.org/2000/svg" viewBox="18 18 72 72" width="512" height="512">
  <title>SysCare</title>
  <rect x="18" y="18" width="72" height="72" rx="16" fill="{FUNDO}"/>
  <path d="{caminho_escudo(K_ICONE, D_ICONE, D_ICONE)}" fill="{BRANCO}"/>
  <path d="{caminho_pulso(K_ICONE, D_ICONE, D_ICONE)}" fill="none" stroke="{FUNDO}" stroke-width="{_fmt(LARGURA_PULSO * K_ICONE)}"
        stroke-linecap="round" stroke-linejoin="round"/>
</svg>
""")
    desenhar(1024).save(pasta_icone / "icone_1024.png")
    print("gerado", (pasta_icone / "icone_1024.png").relative_to(APP))
    # Logo da tela de entrada: 96 dp em telas 3x.
    desenhar(288).save(pasta_icone / "logo_app.png")
    print("gerado", (pasta_icone / "logo_app.png").relative_to(APP))

    if len(sys.argv) > 1:  # previas: como os lancadores recortam o icone
        previas = Path(sys.argv[1])
        previas.mkdir(parents=True, exist_ok=True)
        tela = Image.new("RGBA", (3 * 220 + 40, 260), "#E8EEEC")
        for i, img in enumerate((desenhar(192, "circulo"), desenhar(192), desenhar(48).resize((192, 192), Image.NEAREST))):
            tela.alpha_composite(img, (20 + i * 220, 34))
        tela.save(previas / "previa_icone.png")
        print("previa em", previas / "previa_icone.png")


if __name__ == "__main__":
    main()
