/* Cloth for the wardrobe: XPBD in small steps (Macklin et al. 2019), layers kept apart point by point
   (M. Mueller, Ten Minute Physics 15). gcc -O3 -march=native -ffast-math -shared -fPIC drape.c -o drape.so -lm */
#include <math.h>
#include <stdlib.h>
#include <string.h>
typedef struct { int nx, ny, nz; float o[3], h; const float *d; } Grid;
static inline float sample(const Grid *g, const float *p, float *n) {
    float f[3]; int i[3]; const int dim[3] = {g->nx, g->ny, g->nz};
    for (int k = 0; k < 3; k++) { f[k] = (p[k] - g->o[k]) / g->h; if (f[k] < 0 || f[k] >= dim[k] - 1) { if (n) n[0] = n[1] = n[2] = 0; return 1e3f; } i[k] = (int)f[k]; f[k] -= i[k]; }
    const float *q = g->d + ((size_t)i[0] * g->ny + i[1]) * g->nz + i[2]; const size_t X = (size_t)g->ny * g->nz, Y = g->nz;
    float a = q[0], b = q[1], c = q[Y], d = q[Y + 1], e = q[X], j = q[X + 1], k = q[X + Y], l = q[X + Y + 1], x = f[0], y = f[1], z = f[2];
    float c00 = a + (e - a) * x, c01 = b + (j - b) * x, c10 = c + (k - c) * x, c11 = d + (l - d) * x, c0 = c00 + (c10 - c00) * y, c1 = c01 + (c11 - c01) * y;
    if (n) {
        n[2] = c1 - c0; n[1] = (c10 - c00) * (1 - z) + (c11 - c01) * z;
        n[0] = ((e - a) * (1 - y) + (k - c) * y) * (1 - z) + ((j - b) * (1 - y) + (l - d) * y) * z;
        float s = sqrtf(n[0] * n[0] + n[1] * n[1] + n[2] * n[2]); if (s > 1e-9f) { n[0] /= s; n[1] /= s; n[2] /= s; }
    }
    return c0 + (c1 - c0) * z;
}
static inline void link_(float *x, const float *w, int a, int b, float L, float alpha, float squash) {
    float d[3] = {x[3 * a] - x[3 * b], x[3 * a + 1] - x[3 * b + 1], x[3 * a + 2] - x[3 * b + 2]}, s = sqrtf(d[0] * d[0] + d[1] * d[1] + d[2] * d[2]), ww = w[a] + w[b];
    if (ww <= 0 || s < 1e-9f) return; float C = s - L; if (C < 0) alpha *= squash; float l = -C / (ww + alpha) / s;
    for (int k = 0; k < 3; k++) { x[3 * a + k] += w[a] * l * d[k]; x[3 * b + k] -= w[b] * l * d[k]; }
}
/* E: edges with rest lengths L and compliance ce; B: the two points across each edge, flat apart by Lb, compliance cb each.
   sd: signed distance to what lies under it; dm: how far off that it may be (belts, straps), eased in over `press` of the run. */
int drape(int n, float *x, float *v, const float *w, int ne, const int *E, const float *L, float ce, float squash, int nb, const int *B, const float *Lb, const float *cb,
          int nx, int ny, int nz, float ox, float oy, float oz, float h, const float *sd, const float *dm, const float *pin, const float *pk, const float *rest,
          int steps, float dt, float gz, float thick, float fric, float r, float damp, int every, float press, const float *wind) {
    Grid S = {nx, ny, nz, {ox, oy, oz}, h, sd}, D = {nx, ny, nz, {ox, oy, oz}, h, dm}; float *p = malloc(12 * (size_t)n); int *head = 0, *next = malloc(4 * (size_t)n), np = 0, cap = 1 << 20, *pa = malloc(8 * (size_t)cap); float *pr = malloc(4 * (size_t)cap); const int H = 1 << 18; head = malloc(4 * (size_t)H); float r2 = r * r, reach = r * 1.6f;
    for (int t = 0; t < steps; t++) {
        float ease = press > 0 ? fminf(1, (t + 1) / (press * steps)) : 1, dt2 = dt * dt, dmp = fmaxf(0, 1 - damp * dt);
        for (int i = 0; i < n; i++) { p[3 * i] = x[3 * i]; p[3 * i + 1] = x[3 * i + 1]; p[3 * i + 2] = x[3 * i + 2]; if (w[i] > 0) { v[3 * i + 2] += gz * dt; if (wind) for (int k = 0; k < 3; k++) v[3 * i + k] += wind[3 * i + k] * dt; for (int k = 0; k < 3; k++) { v[3 * i + k] *= dmp; float s = v[3 * i + k] * dt; x[3 * i + k] += fmaxf(-.0025f, fminf(.0025f, s)); } } }
        if (r > 0 && t % every == 0) {
            memset(head, 255, 4 * (size_t)H); np = 0;
#define HASH(a, b, c) ((((unsigned)(a) * 73856093u) ^ ((unsigned)(b) * 19349663u) ^ ((unsigned)(c) * 83492791u)) & (H - 1))
            for (int i = 0; i < n; i++) {
                int c[3]; for (int k = 0; k < 3; k++) c[k] = (int)floorf(x[3 * i + k] / reach);
                for (int a = -1; a <= 1; a++) for (int b = -1; b <= 1; b++) for (int e = -1; e <= 1; e++)
                    for (int j = head[HASH(c[0] + a, c[1] + b, c[2] + e)]; j >= 0; j = next[j]) {
                        int cj[3]; int same = 1; for (int k = 0; k < 3; k++) { cj[k] = (int)floorf(x[3 * j + k] / reach); if (cj[k] != c[k] + (k == 0 ? a : k == 1 ? b : e)) same = 0; } if (!same) continue;
                        float q = 0, u = 0; for (int k = 0; k < 3; k++) { float s = x[3 * i + k] - x[3 * j + k]; q += s * s; s = rest[3 * i + k] - rest[3 * j + k]; u += s * s; }
                        if (q < reach * reach && np < cap) { float m = u < r2 ? sqrtf(u) * .95f : r; if (u < r2 * .36f) continue; pa[2 * np] = i; pa[2 * np + 1] = j; pr[np++] = m; }
                    }
                int k = HASH(c[0], c[1], c[2]); next[i] = head[k]; head[k] = i;
            }
        }
        float al = ce / dt2;
        if (t & 1) { for (int i = 0; i < ne; i++) link_(x, w, E[2 * i], E[2 * i + 1], L[i], al, squash); for (int i = 0; i < nb; i++) link_(x, w, B[2 * i], B[2 * i + 1], Lb[i], cb[i] / dt2, 1); }
        else { for (int i = ne - 1; i >= 0; i--) link_(x, w, E[2 * i], E[2 * i + 1], L[i], al, squash); for (int i = nb - 1; i >= 0; i--) link_(x, w, B[2 * i], B[2 * i + 1], Lb[i], cb[i] / dt2, 1); }
        for (int i = 0; i < np; i++) {
            int a = pa[2 * i], b = pa[2 * i + 1]; float d[3], q = 0; for (int k = 0; k < 3; k++) { d[k] = x[3 * a + k] - x[3 * b + k]; q += d[k] * d[k]; } float m = pr[i], ww = w[a] + w[b]; if (q >= m * m || q < 1e-14f || ww <= 0) continue; q = sqrtf(q); float l = (m - q) / q / ww;
            for (int k = 0; k < 3; k++) { float va = x[3 * a + k] - p[3 * a + k], vb = x[3 * b + k] - p[3 * b + k], mid = .5f * (va + vb); x[3 * a + k] += w[a] * l * d[k] + (w[a] > 0) * (mid - va) * .15f; x[3 * b + k] -= w[b] * l * d[k] - (w[b] > 0) * (mid - vb) * .15f; }
        }
        for (int i = 0; i < n; i++) {
            if (w[i] <= 0) continue; float N[3];
            if (pk[i] > 0) for (int k = 0; k < 3; k++) x[3 * i + k] += (pin[3 * i + k] - x[3 * i + k]) * pk[i];
            float d = sample(&S, x + 3 * i, N); if (d > 1e2f) continue; float th = thick, top = 1e3f; if (dm) { top = sample(&D, x + 3 * i, 0); if (top < 1e2f) { top = top + (1 - ease) * .08f; if (d > top) { float m = fminf(d - top, .0012f); for (int k = 0; k < 3; k++) x[3 * i + k] -= N[k] * m; d -= m; } } }
            if (d < th) { float m = fminf(th - d, .004f), tv[3], dn = 0; for (int k = 0; k < 3; k++) { x[3 * i + k] += N[k] * m; tv[k] = x[3 * i + k] - p[3 * i + k]; dn += tv[k] * N[k]; } float f = fminf(1, fric * (top < .05f ? 2 : 1)); for (int k = 0; k < 3; k++) x[3 * i + k] -= (tv[k] - dn * N[k]) * f; }
        }
        for (int i = 0; i < 3 * n; i++) v[i] = (x[i] - p[i]) / dt;
    }
    free(p); free(next); free(head); free(pa); free(pr); return np;
}
