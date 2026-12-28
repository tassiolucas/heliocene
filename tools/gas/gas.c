// Gás 3D: advecção semilagrangiana, confinamento de vórtices e projeção de pressão.
// Uso: gas poeira|fogo <saida.rgba>   (chamado por folha.py)
// Grava uma folha de 8 x 8 quadros RGBA, já iluminados.
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#define N 104
#define ID(i, j, k) ((i) + N * ((j) + N * (k)))
#define V (N * N * N)
#define FOR for (int k = 1; k < N - 1; k++) for (int j = 1; j < N - 1; j++) for (int i = 1; i < N - 1; i++)
typedef float *G;
static G novo(void) { return calloc(V, 4); }
static inline float pega(const float *a, float x, float y, float z) {
	x = fminf(fmaxf(x, 0.5f), N - 1.51f); y = fminf(fmaxf(y, 0.5f), N - 1.51f); z = fminf(fmaxf(z, 0.5f), N - 1.51f);
	int i = x, j = y, k = z; float f = x - i, g = y - j, h = z - k; const float *p = a + ID(i, j, k);
	#define L(o) ((p[o] * (1 - f) + p[(o) + 1] * f) * (1 - g) + (p[(o) + N] * (1 - f) + p[(o) + N + 1] * f) * g)
	return L(0) * (1 - h) + L(N * N) * h;
}
static void leva(G d, const float *s, G u, G v, G w, float dt) {
	#pragma omp parallel for
	FOR {
		int q = ID(i, j, k);
		float x = i - .5f * dt * u[q], y = j - .5f * dt * v[q], z = k - .5f * dt * w[q];
		d[q] = pega(s, i - dt * pega(u, x, y, z), j - dt * pega(v, x, y, z), k - dt * pega(w, x, y, z));
	}
}
// MacCormack: corrige o borrão da advecção, limitado aos vizinhos.
static void nitido(G d, G s, G t1, G t2, G u, G v, G w, float dt) {
	leva(t1, s, u, v, w, dt); leva(t2, t1, u, v, w, -dt);
	#pragma omp parallel for
	FOR {
		int q = ID(i, j, k); float c = t1[q] + .5f * (s[q] - t2[q]), lo = 1e9, hi = -1e9;
		int a = fminf(fmaxf(i - dt * u[q], 0), N - 2), b = fminf(fmaxf(j - dt * v[q], 0), N - 2), e = fminf(fmaxf(k - dt * w[q], 0), N - 2);
		for (int m = 0; m < 8; m++) { float z = s[ID(a + (m & 1), b + (m >> 1 & 1), e + (m >> 2))]; lo = fminf(lo, z); hi = fmaxf(hi, z); }
		d[q] = fminf(fmaxf(c, lo), hi);
	}
}
// Luz: sombra própria até o Sol, claridade do céu e brilho do calor, por raios em y.
#define TAM 192
#define LADO 8
static unsigned char folha[TAM * LADO][TAM * LADO][4];
static void retrata(int f, const float *d, const float *h, G luz, int fogo) {
	const float lx = -.52f, ly = -.48f, lz = .71f, K = fogo ? .30f : .26f;
	#pragma omp parallel for
	FOR { int q = ID(i, j, k); if (d[q] < .003f && !(k % 2)) { luz[q] = 1; }
		float s = 0, c = 0; for (int m = 1; m < 26; m++) { float x = i + lx * m * 2, y = j + ly * m * 2, z = k + lz * m * 2; if (x < 1 || y < 1 || z < 1 || x > N - 2 || y > N - 2 || z > N - 2) break; s += pega(d, x, y, z) * 2; if (m < 9) c += pega(d, i, j, k + m * 2) * 2; }
		luz[q] = 1.05f * (.72f * expf(-s * K) + .28f * expf(-s * K * .25f)) + .30f * expf(-c * K * .6f) + .10f; }
	#pragma omp parallel for
	for (int py = 0; py < TAM; py++) for (int px = 0; px < TAM; px++) {
		float x = (px + .5f) / TAM * (N - 8) + 4, z = N - 4 - (py + .5f) / TAM * (N - 8), tr = 1, r = 0, g = 0, b = 0;
		for (float y = 1.5f; y < N - 2 && tr > .01f; y += .75f) {
			float de = pega(d, x, y, z), ca = fogo ? pega(h, x, y, z) : 0; if (de < .002f) continue;
			float a = 1 - expf(-de * (fogo ? .26f : .17f) * .75f), li = pega(luz, x, y, z), al = fogo ? .30f : .90f;
			float q = fminf(1, ca * 1.25f), e = q * q * 1.25f;
			r += tr * a * (al * li + e * 1.00f); g += tr * a * (al * .97f * li + e * (.06f + .50f * q * q)); b += tr * a * (al * .94f * li + e * (.005f + .16f * q * q * q)); tr *= 1 - a;
		}
		float al = 1 - tr, bo = fminf(1, fmaxf(0, (TAM * .5f - hypotf(px - TAM / 2 + .5f, py - TAM / 2 + .5f)) / 14)), fim = fminf(1, (64 - f) / 18.f);
		unsigned char *o = folha[f / LADO * TAM + py][f % LADO * TAM + px]; float c[3] = {r, g, b};
		for (int m = 0; m < 3; m++) o[m] = 255 * powf(fminf(1, al > .004f ? c[m] / al : 0), .4545f);
		o[3] = 255 * al * bo * fim;
	}
}
static float acaso(void) { return rand() / (float)RAND_MAX; }
int main(int c, char **a) {
	int fogo = !strcmp(a[1], "fogo"); srand(fogo ? 11 : 5);
	G u = novo(), v = novo(), w = novo(), d = novo(), h = novo(), t[8]; for (int i = 0; i < 8; i++) t[i] = novo();
	enum { MAX = 150 }; int S = fogo ? 120 : 140; float bx[MAX], by[MAX], bz[MAX], bf[MAX], vx[MAX], vy[MAX], vz[MAX];
	for (int i = 0; i < S; i++) { float p = 6.2832f * acaso(), q = 2 * acaso() - 1, r = sqrtf(1 - q * q), m = cbrtf(acaso()) * 1.25f; bx[i] = m * r * cosf(p); by[i] = m * r * sinf(p); bz[i] = m * q; bf[i] = .25f + 1.1f * acaso() * acaso();
		vx[i] = bx[i] + (acaso() - .5f) * 1.5f; vy[i] = by[i] + (acaso() - .5f) * 1.5f; vz[i] = bz[i] + (acaso() - .5f) * 1.5f; }
	float C = N * .5f, R = N * (fogo ? .13f : .145f), F = fogo ? 3.4f : 2.3f;
	for (int f = 0; f < 66; f++) {
		for (int sub = 0; sub < 2; sub++) {
			float dt = .55f;
			if (f < (fogo ? 5 : 4)) {   // sopros curtos que saem do centro
				#pragma omp parallel for
				FOR for (int s = 0; s < S; s++) {
					float x = i - C - bx[s] * R, y = j - C - by[s] * R, z = k - C - bz[s] * R, g = expf(-(x * x + y * y + z * z) / (R * R * .10f * (.4f + bf[s])));
					if (g < .02f) continue;
					int q = ID(i, j, k); u[q] += g * vx[s] * F * .30f; v[q] += g * vy[s] * F * .30f; w[q] += g * vz[s] * F * .30f;
					d[q] = fminf(1.6f, d[q] + g * .30f); if (fogo) h[q] = fminf(1.5f, h[q] + g * .5f);
				}
			}
			G T[3] = {t[0], t[1], t[2]};
			leva(T[0], u, u, v, w, dt); leva(T[1], v, u, v, w, dt); leva(T[2], w, u, v, w, dt);
			nitido(t[3], d, t[4], t[5], u, v, w, dt); memcpy(d, t[3], V * 4);
			nitido(t[3], h, t[4], t[5], u, v, w, dt); memcpy(h, t[3], V * 4);
			memcpy(u, T[0], V * 4); memcpy(v, T[1], V * 4); memcpy(w, T[2], V * 4);
			float ar = fogo ? .955f : .965f, some = fogo ? .985f : .986f, esfria = .945f;
			for (int q = 0; q < V; q++) { u[q] *= ar; v[q] *= ar; w[q] = w[q] * ar + h[q] * .035f; d[q] *= some; h[q] *= esfria; }
			// redemoinhos
			#pragma omp parallel for
			FOR { int q = ID(i, j, k);
				float ox = (w[q + N] - w[q - N] - v[q + N * N] + v[q - N * N]) * .5f, oy = (u[q + N * N] - u[q - N * N] - w[q + 1] + w[q - 1]) * .5f, oz = (v[q + 1] - v[q - 1] - u[q + N] + u[q - N]) * .5f;
				t[0][q] = ox; t[1][q] = oy; t[2][q] = oz; t[3][q] = sqrtf(ox * ox + oy * oy + oz * oz); }
			float eps = fogo ? .42f : .30f;
			#pragma omp parallel for
			for (int k = 2; k < N - 2; k++) for (int j = 2; j < N - 2; j++) for (int i = 2; i < N - 2; i++) { int q = ID(i, j, k);
				float x = t[3][q + 1] - t[3][q - 1], y = t[3][q + N] - t[3][q - N], z = t[3][q + N * N] - t[3][q - N * N], l = 1 / (sqrtf(x * x + y * y + z * z) + 1e-5f);
				u[q] += eps * dt * l * (y * t[2][q] - z * t[1][q]); v[q] += eps * dt * l * (z * t[0][q] - x * t[2][q]); w[q] += eps * dt * l * (x * t[1][q] - y * t[0][q]); }
			// pressão, com um pouco de expansão no começo
			G p = t[6], dv = t[7]; memset(p, 0, V * 4);
			#pragma omp parallel for
			FOR { int q = ID(i, j, k); dv[q] = .5f * (u[q + 1] - u[q - 1] + v[q + N] - v[q - N] + w[q + N * N] - w[q - N * N]) - (fogo ? .10f : .03f) * h[q] - (f < 6 ? .05f * d[q] : 0); }
			for (int it = 0; it < 44; it++) for (int cor = 0; cor < 2; cor++) {
				#pragma omp parallel for
				for (int k = 1; k < N - 1; k++) for (int j = 1; j < N - 1; j++) for (int i = 1 + ((j + k + cor) & 1); i < N - 1; i += 2) { int q = ID(i, j, k);
					p[q] += 1.7f * ((p[q + 1] + p[q - 1] + p[q + N] + p[q - N] + p[q + N * N] + p[q - N * N] - dv[q]) / 6 - p[q]); }
			}
			#pragma omp parallel for
			FOR { int q = ID(i, j, k); u[q] -= .5f * (p[q + 1] - p[q - 1]); v[q] -= .5f * (p[q + N] - p[q - N]); w[q] -= .5f * (p[q + N * N] - p[q - N * N]); }
		}
		if (f >= 2) retrata(f - 2, d, h, t[0], fogo);
	}
	FILE *o = fopen(a[2], "wb"); fwrite(folha, 1, sizeof folha, o); fclose(o);
	return 0;
}
