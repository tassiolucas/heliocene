"""Ilustrações das cartas, pintadas pelo FLUX.2 klein 4B (pesos abertos, Apache-2.0).

Precisa de uma placa de vídeo com 16 GB ou mais; no Google Colab, uma L4 serve:
    pip install -U diffusers transformers accelerate
    python3 ilustracoes.py [carta ...]      (sem nomes, refaz todas)

As peças que já têm modelo 3D usam o desenho de assets/cartas como referência,
para a figura da carta ser a mesma peça que aparece na nave.
Grava em assets/ilustracoes/<carta>.webp. A semente de cada carta foi escolhida a olho.
"""
import sys
from pathlib import Path

from PIL import Image

RAIZ = Path(__file__).resolve().parent.parent
ESTILO = (
    "Hand-painted gouache illustration in the spirit of mid-century space exploration posters, visible brush texture, "
    "bold simplified shapes, crisp silhouette, warm key light from the left and deep navy shadows, limited palette of "
    "cream white, navy blue, {c}. One single machine, large and centered, fully inside the frame, plausible engineering. "
    "No text, no letters, no logos, no flags, no border.")
CORES = {
    "tripulacao": "sky blue and gold", "propulsor": "burnt orange and gold", "robo": "coral red and sand",
    "refinaria": "ochre yellow and teal", "gerador": "leaf green and gold", "reator": "violet and magenta glow",
    "radiador": "icy turquoise and red-hot orange"}
REFERENCIA = "Repaint the spacecraft module from the reference image as an illustration, keeping its design, parts and proportions. "

# carta: (tipo, semente, lugar e escala da referência 3D ou None, pede pintura até a borda, descrição)
CARTAS = {
    "capsula_criogenica": ("tripulacao", 2, (0.5, 1.0), False,
        "The crew capsule with its cryogenic rocket stage coasts in low orbit, the curved blue Earth below, one tiny astronaut on a tether beside the hatch for scale."),
    "motor_nuclear_termico": ("propulsor", 12, (0.6, 0.8), True,
        "A broad glowing pale-orange rocket exhaust plume pours out of the wide open end of the ribbed bell nozzle on the far left and streams away to the left edge of the picture. Nothing else glows. Black space with a few stars."),
    "propulsor_hall": ("propulsor", 11, (0.64, 0.8), True,
        "Soft violet plasma plumes stream out of the four round thrusters on the far left side and fade away toward the left edge of the picture. The two spheres are plain shiny gold xenon tanks and do not glow. Black space with a few stars."),
    "motor_ionico": ("propulsor", 12, (0.64, 0.8), True,
        "A wide, faint, perfectly straight pale-blue ion beam streams out from behind the big round disc toward the left edge of the picture. The two spheres are plain shiny gold xenon tanks. Deep space with a few stars."),
    "vela_fotonica": ("propulsor", 2, (0.5, 1.0), False,
        "The huge mirror-like square light sail catches golden sunlight, tiny probe body at its center, large Sun glow at the left edge."),
    "painel_fotovoltaico": ("gerador", 2, (0.5, 1.0), False,
        "The long deep-blue solar panel wings spread wide from a small truss body, bright Sun glare, space."),
    "gerador_nuclear": ("gerador", 1, (0.5, 1.0), False,
        "The nuclear Brayton power generator with its white radiator wings and truss, dull orange glow at the shielded reactor end, space."),
    "robo_minerador": ("robo", 2, (0.5, 1.0), False,
        "The six-wheeled mining rover with its two bucket drums digs grey lunar soil, dust flying, black sky, low sun."),
    "refinaria_isru": ("refinaria", 3, (0.5, 1.0), False,
        "The compact ore refinery plant with tanks and a distillation column stands on a dusty grey asteroid plain, a little steam venting, black sky."),
    "robo_saltador": ("robo", 2, None, False,
        "A spring-legged hopping robot with a compact cube body, three folded metal legs, one camera eye and a small drill below it, leaping high over the boulders of a tiny asteroid, black starry sky."),
    "laser_prospeccao": ("robo", 11, None, True,
        "Side view of a tracked prospecting robot on grey asteroid ground, its big white laser cannon points right, and a thin bright red beam leaves exactly from the center of the open muzzle and runs straight along the barrel axis to a boulder at the right edge, where a small puff of glowing vapor rises. Black sky."),
    "rover_escavador": ("robo", 24, None, False,
        "A bucket-wheel excavator machine like those used in open-pit mines, shrunk to a robot rover: a huge vertical wheel with eight toothed buckets around its rim, held low at the front end of a short boom, biting into a bank of rust-red Martian soil, dust flying. Flat boxy unmanned body, camera mast, antenna, four metal mesh wheels. Salmon pink sky."),
    "forno_solar": ("refinaria", 23, None, False,
        "A solar furnace on the Moon: a big concave hexagonal-tile mirror stands on the right side facing left. From the whole mirror surface a wide cone of golden light converges leftward to one small bright point on top of a small ceramic crucible that stands on a tripod at the left, full of glowing orange molten rock. Cone wide at the mirror, pointed at the crucible. Grey ground, black sky."),
    "eletrolise_regolito": ("refinaria", 13, None, True,
        "A molten metal electrolysis machine on the Moon: a squat round steel vat with a large cutaway opening showing a smooth calm pool of glowing orange liquid rock, three thick dark electrode rods dipping into the liquid from a metal lid, and a pipe from the lid to a round white oxygen tank beside it. No flames, no smoke. Grey ground, black sky."),
    "biomineracao": ("refinaria", 3, None, False,
        "A biomining plant: three tall transparent glass bioreactor cylinders full of bubbling green liquid with crushed dark ore at the bottom, steel frame, pipes and small valves, standing inside an asteroid cavern."),
    "concentrador_stirling": ("gerador", 11, None, True,
        "A solar power spacecraft floating in empty space: a large dish mirror made of petal-shaped reflective panels, three thin struts holding a small cylindrical golden engine in front of the dish at its focus, a short truss behind the dish. Bright Sun at the upper left. No ground, no base, no legs."),
    "cabo_eletrodinamico": ("gerador", 12, None, True,
        "A small boxy spacecraft with two little solar panels at the upper right, unrolling one single extremely long thin straight glowing cable diagonally down to a small metal ball at the lower left, high above the cloud bands of a giant striped planet like Jupiter in cream, ochre and green that fills the lower half of the picture."),
    "reator_esferas": ("reator", 13, None, True,
        "An upright rounded steel nuclear reactor vessel with a large cutaway window showing hundreds of plain smooth glowing pink graphite spheres piled inside, coolant pipes at the top and at the bottom, dark background."),
    "reator_sal_fundido": ("reator", 1, None, False,
        "A molten salt nuclear reactor: a cylindrical vessel with a cutaway showing luminous turquoise-violet liquid salt swirling around graphite columns, looped pipes and a pump on one side, dark background."),
    "reator_rapido": ("reator", 2, None, False,
        "A compact fast-neutron space reactor: a short hexagonal bundle of metal fuel rods glowing magenta at its core, surrounded by rotating control drums and silver liquid-metal pipes, a conical shadow shield on top, black space."),
    "reator_fusao": ("reator", 12, None, True,
        "A tokamak fusion reactor: a big donut-shaped metal ring seen from above at an angle, with a clear hole in the middle, wrapped by twelve thick evenly spaced rectangular magnet coils, and a quarter of the donut cut away to reveal a bright pink tube of plasma running inside the ring. Black space."),
    "radiador_tubos": ("radiador", 1, None, False,
        "A heat-pipe radiator for spacecraft: two big flat rectangular panels made of parallel tubes, glowing from red near the central pipe to dark at the edges, attached to a short truss, black space."),
    "radiador_gotas": ("radiador", 13, None, True,
        "A spacecraft heat radiator: a long straight metal bar with nozzles at the top sprays a wide curtain of thousands of tiny separate glowing orange droplets downward through empty black space, the curtain narrows like a funnel into a small metal collector at the bottom, one slim truss connects bar and collector at the side. Nothing behind the droplets, only black space and stars."),
    "radiador_fita": ("radiador", 11, None, True,
        "A conveyor belt heat radiator floating in space: one very wide flat thin metal ribbon stretched as a long loop between two metal rollers far apart, the upper run glows red-hot fading to dark toward the far roller, slim truss frame, no feet, black space with stars."),
    "radiador_dobravel": ("radiador", 3, None, False,
        "A deployable radiator in space: accordion-folded white panels unfolding like a paper fan from a cylindrical hub, the inner folds glowing warm orange, black space."),
}


def referencia(nome, x, escala):
    m = Image.open(RAIZ / f"assets/cartas/{nome}.png").convert("RGBA")
    s = min(900 / m.width, 660 / m.height) * escala
    m = m.resize((int(m.width * s), int(m.height * s)), Image.LANCZOS)
    fundo = Image.new("RGB", (1024, 768), (28, 36, 58))
    fundo.paste(m, (int(1024 * x - m.width / 2), (768 - m.height) // 2), m)
    return fundo


def acabar(im, semente):
    """Corta a margem de papel que o modelo às vezes pinta (maior nas sementes acima de 10) e reduz."""
    m = 48 if semente > 10 else 16
    return im.convert("RGB").crop((m, m * 3 // 4, 1024 - m, 768 - m * 3 // 4)).resize((768, 576), Image.LANCZOS)


if __name__ == "__main__":
    import torch
    from diffusers import Flux2KleinPipeline

    pipe = Flux2KleinPipeline.from_pretrained("black-forest-labs/FLUX.2-klein-4B", torch_dtype=torch.bfloat16).to("cuda")
    saida = RAIZ / "assets/ilustracoes"
    saida.mkdir(exist_ok=True)
    for nome in sys.argv[1:] or CARTAS:
        tipo, semente, ref, borda, texto = CARTAS[nome]
        extra = {"image": [referencia(nome, *ref)]} if ref else {}
        estilo = ESTILO.format(c=CORES[tipo])
        if borda:
            estilo = estilo.replace("no border.", "no border, painted to the very edges.")
        im = pipe(prompt=(REFERENCIA if ref else "") + texto + " " + estilo, width=1024, height=768,
                  num_inference_steps=4, guidance_scale=1.0, generator=torch.Generator("cuda").manual_seed(semente), **extra).images[0]
        acabar(im, semente).save(saida / f"{nome}.webp", quality=86, method=6)
