// Ricuce la pianta della città di Junta su una griglia: aree compatte, grandi quanto serve,
// che si toccano solo dove il regolamento le collega (ricottura simulata).
// Ingresso (stdin): W H, griglia (W*H etichette: 0..N-1 aree, 32 terra libera, 33 vietato),
// matrice req 32x32, obiettivi di area (N valori). Uscita (stdout): la griglia finale.
#include <stdio.h>
#include <stdlib.h>
#include <math.h>
#include <string.h>

#define N 32
#define LIB 32
#define VIET 33
static int W, H, *g;
static int req[N][N];
static int tgt[N], area[N];
static int K[34][34];
static const int LMIN = 7;  // un confine deve essere lungo almeno 5 celle (150 px) per vedersi

static unsigned long long s = 88172645463325252ULL;
static inline unsigned long long rnd(void) { s ^= s << 13; s ^= s >> 7; s ^= s << 17; return s; }
static inline double urnd(void) { return (rnd() >> 11) * (1.0 / 9007199254740992.0); }

static double wA = 3.0, wP = 1.8, wM = 120.0, wE = 25.0;

static double pen(int i, int j) {
	if (i >= N || j >= N || i == j) return 0;
	int k = K[i][j];
	if (req[i][j]) return k < LMIN ? wM * (LMIN - k) : 0;
	return wE * k;
}
static double penA(int r, int a) {
	if (r >= N) return 0;
	double d = a - tgt[r];
	return wA * d * d / tgt[r];
}
static inline int at(int x, int y) { if (x < 0 || y < 0 || x >= W || y >= H) return VIET; return g[y * W + x]; }

// togliere la cella (x,y) all'area a la spezza? (test del punto semplice sugli 8 vicini)
static int spezza(int x, int y, int a) {
	static const int dx[8] = {1, 1, 0, -1, -1, -1, 0, 1}, dy[8] = {0, 1, 1, 1, 0, -1, -1, -1};
	int v[8];
	for (int k = 0; k < 8; k++) v[k] = at(x + dx[k], y + dy[k]) == a;
	// numero di connessione (4-connessione): la cella è «semplice» se vale 1
	int comp = 0;
	for (int k = 0; k < 8; k += 2) comp += v[k] - v[k] * v[(k + 1) % 8] * v[(k + 2) % 8];
	return comp != 1;
}

int main(int argc, char **argv) {
	long iter = argc > 1 ? atol(argv[1]) : 40000000L;
	if (scanf("%d %d", &W, &H) != 2) return 1;
	g = malloc(sizeof(int) * W * H);
	for (int i = 0; i < W * H; i++) scanf("%d", &g[i]);
	for (int i = 0; i < N; i++) for (int j = 0; j < N; j++) scanf("%d", &req[i][j]);
	int n = 0;
	while (n < N && scanf("%d", &tgt[n]) == 1) n++;
	for (int i = 0; i < W * H; i++) if (g[i] < N) area[g[i]]++;
	for (int y = 0; y < H; y++) for (int x = 0; x < W; x++) {
		int a = at(x, y);
		int b = at(x + 1, y);
		if (x + 1 < W && a != b) { K[a][b]++; K[b][a]++; }
		b = at(x, y + 1);
		if (y + 1 < H && a != b) { K[a][b]++; K[b][a]++; }
	}
	double T0 = 6.0, T1 = 0.02;
	static const int ox[4] = {1, -1, 0, 0}, oy[4] = {0, 0, 1, -1};
	for (long it = 0; it < iter; it++) {
		double T = T0 * pow(T1 / T0, (double)it / iter);
		int x = rnd() % W, y = rnd() % H;
		int a = g[y * W + x];
		if (a == VIET) continue;
		int d = rnd() % 4;
		int b = at(x + ox[d], y + oy[d]);
		if (b == VIET || b == a) continue;
		if (a < N && (area[a] <= 20 || spezza(x, y, a))) continue;
		// variazione di energia
		double dE = 0;
		if (a < N) dE += penA(a, area[a] - 1) - penA(a, area[a]);
		if (b < N) dE += penA(b, area[b] + 1) - penA(b, area[b]);
		int nb[4];
		for (int k = 0; k < 4; k++) nb[k] = at(x + ox[k], y + oy[k]);
		// coppie toccate: (a,l) e (b,l)
		int coppie[16][2], nc = 0;
		for (int k = 0; k < 4; k++) {
			int l = nb[k];
			coppie[nc][0] = a; coppie[nc][1] = l; nc++;
			coppie[nc][0] = b; coppie[nc][1] = l; nc++;
		}
		double prima = 0, dopo = 0;
		// penalità prima (coppie distinte)
		for (int k = 0; k < nc; k++) {
			int dup = 0;
			for (int q = 0; q < k; q++) if ((coppie[q][0] == coppie[k][0] && coppie[q][1] == coppie[k][1]) || (coppie[q][0] == coppie[k][1] && coppie[q][1] == coppie[k][0])) dup = 1;
			if (!dup) prima += pen(coppie[k][0], coppie[k][1]);
		}
		int per = 0;
		for (int k = 0; k < 4; k++) {
			int l = nb[k];
			if (l != a) { K[a][l]--; K[l][a]--; per--; }
			if (l != b) { K[b][l]++; K[l][b]++; per++; }
		}
		for (int k = 0; k < nc; k++) {
			int dup = 0;
			for (int q = 0; q < k; q++) if ((coppie[q][0] == coppie[k][0] && coppie[q][1] == coppie[k][1]) || (coppie[q][0] == coppie[k][1] && coppie[q][1] == coppie[k][0])) dup = 1;
			if (!dup) dopo += pen(coppie[k][0], coppie[k][1]);
		}
		dE += dopo - prima + wP * per;
		if (dE <= 0 || urnd() < exp(-dE / T)) {
			g[y * W + x] = b;
			if (a < N) area[a]--;
			if (b < N) area[b]++;
		} else {
			for (int k = 0; k < 4; k++) {
				int l = nb[k];
				if (l != a) { K[a][l]++; K[l][a]++; }
				if (l != b) { K[b][l]--; K[l][b]--; }
			}
		}
	}
	for (int y = 0; y < H; y++) { for (int x = 0; x < W; x++) printf("%d ", g[y * W + x]); printf("\n"); }
	// rapporto su stderr
	for (int i = 0; i < n; i++) for (int j = i + 1; j < n; j++) {
		if (req[i][j] && K[i][j] < LMIN) fprintf(stderr, "MANCA %d %d (%d)\n", i, j, K[i][j]);
		if (!req[i][j] && K[i][j] > 0) fprintf(stderr, "EXTRA %d %d (%d)\n", i, j, K[i][j]);
	}
	for (int i = 0; i < n; i++) fprintf(stderr, "A %d %d %d\n", i, area[i], tgt[i]);
	return 0;
}
