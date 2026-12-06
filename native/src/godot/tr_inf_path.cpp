#include "tr_inf_path.h"

#include <godot_cpp/core/class_db.hpp>

#include <algorithm>
#include <cmath>
#include <queue>

namespace godot {

static const int AX[4][2] = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } };
static const int DG[4][2] = { { 1, 1 }, { -1, 1 }, { 1, -1 }, { -1, -1 } };

void TRInfPath::_bind_methods() {
	ClassDB::bind_method(D_METHOD("setup", "sqw", "sqh", "sqd", "tri_dear"), &TRInfPath::setup);
	ClassDB::bind_method(D_METHOD("set_own", "keys"), &TRInfPath::set_own);
	ClassDB::bind_static_method("TRInfPath", D_METHOD("side_key", "a", "b"), &TRInfPath::side_key);
	ClassDB::bind_method(D_METHOD("dear", "a", "b"), &TRInfPath::dear);
	ClassDB::bind_method(D_METHOD("route", "a", "b", "sea_ok", "sea_mul", "margin", "hw"), &TRInfPath::route);
	ClassDB::bind_method(D_METHOD("way", "a", "b"), &TRInfPath::way);
}

void TRInfPath::setup(int p_sqw, int p_sqh, const PackedInt32Array &p_sqd, const PackedFloat32Array &p_tdear) {
	sqw = p_sqw;
	sqh = p_sqh;
	sqd.assign(p_sqd.ptr(), p_sqd.ptr() + p_sqd.size());
	tdear.assign(p_tdear.ptr(), p_tdear.ptr() + p_tdear.size());
	const size_t n = size_t(sqw * 2 + 1) * size_t(sqh * 2 + 1);
	g.assign(n, 0.0);
	own.assign(n * 4, 0);
	sdear.assign(n * 4, NAN);
	came.assign(n, -1);
	shut.assign(n, 0);
}

void TRInfPath::set_own(const PackedInt64Array &keys) {
	std::fill(own.begin(), own.end(), 0);
	for (int64_t i = 0; i < keys.size(); i++) {
		const int64_t k = keys[i];
		const int64_t ia = k >> 28, ib = k & ((int64_t(1) << 28) - 1);
		const Vector2i a(int(ia >> 14), int(ia & 16383)), b(int(ib >> 14), int(ib & 16383));
		const int s = side_ix(a, b);
		if (s >= 0) own[s] = 1;
	}
}

int TRInfPath::side_ix(Vector2i a, Vector2i b) const {
	int dx = b.x - a.x, dy = b.y - a.y;
	if (dy < 0 || (dy == 0 && dx < 0)) {
		const Vector2i t = a;
		a = b;
		b = t;
		dx = -dx;
		dy = -dy;
	}
	int d;
	if (dx == 1 && dy == 0) d = 0;
	else if (dx == 0 && dy == 1) d = 1;
	else if (dx == 1 && dy == 1) d = 2;
	else if (dx == -1 && dy == 1) d = 3;
	else return -1;
	const int NW = sqw * 2 + 1;
	if (a.x < 0 || a.y < 0 || a.x >= NW || a.y > sqh * 2) return -1;
	return (a.y * NW + a.x) * 4 + d;
}

double TRInfPath::dear_of(Vector2i a, Vector2i b) {
	const int s = side_ix(a, b);
	if (s < 0) return dear(a, b);
	if (std::isnan(sdear[s])) sdear[s] = float(dear(a, b));
	return sdear[s];
}

// as InfRoads._ik
int64_t TRInfPath::side_key(Vector2i a, Vector2i b) {
	const int64_t ia = (int64_t(a.x) << 14) | int64_t(a.y);
	const int64_t ib = (int64_t(b.x) << 14) | int64_t(b.y);
	return (std::min(ia, ib) << 28) | std::max(ia, ib);
}

int TRInfPath::tri_at(double fx_, double fy_) const {
	const int i = int(std::floor(fx_));
	const int j = int(std::floor(fy_));
	if (i < 0 || j < 0 || i >= sqw || j >= sqh) return -1;
	const double fx = fx_ - i, fy = fy_ - j;
	const int k = j * sqw + i;
	const int h = sqd[k] ? (fx > fy ? 0 : 1) : (fx + fy < 1 ? 0 : 1);
	return k * 2 + h;
}

// the triangles on either side of the side's middle (InfRoads._tris), the dearest of the land ones
double TRInfPath::dear(Vector2i a, Vector2i b) const {
	const double mx = (a.x + b.x) / 4.0, my = (a.y + b.y) / 4.0;   // in squares (2 nodes a square)
	double nx = double(b.y - a.y), ny = -double(b.x - a.x);
	const double l = std::sqrt(nx * nx + ny * ny);
	nx = nx / l * .08;
	ny = ny / l * .08;
	double best = -1.0;
	for (int s = 0; s < 2; s++) {
		const int t = s == 0 ? tri_at(mx + nx, my + ny) : tri_at(mx - nx, my - ny);
		if (t >= 0 && t < int(tdear.size()) && tdear[t] >= 0) best = std::max(best, double(tdear[t]));
	}
	return best;
}

// A* (InfRoads.route): the costs in the lattice's units — a step's length by the ground's dearness, along the
// kind's own lines 1/20 of it, the sea for the pipelines sea_mul, a little for going off the straight line
Array TRInfPath::route(Vector2i a, Vector2i b, bool sea_ok, double sea_mul, int margin, double hw) {
	Array out;
	const int W = sqw * 2, H = sqh * 2, NW = W + 1;
	if (a.x < 0 || a.y < 0 || a.x > W || a.y > H || b.x < 0 || b.y < 0 || b.x > W || b.y > H) return out;
	if (a == b) {
		out.push_back(a);
		return out;
	}
	const int lx = std::max(0, std::min(a.x, b.x) - margin), ly = std::max(0, std::min(a.y, b.y) - margin);
	const int hx = std::min(W, std::max(a.x, b.x) + margin), hy = std::min(H, std::max(a.y, b.y) + margin);
	for (int y = ly; y <= hy; y++) {
		const int o = y * NW;
		std::fill(g.begin() + o + lx, g.begin() + o + hx + 1, INFINITY);
		std::fill(shut.begin() + o + lx, shut.begin() + o + hx + 1, 0);
	}
	const double Lx = b.x - a.x, Ly = b.y - a.y;
	const double ll = std::max(std::sqrt(Lx * Lx + Ly * Ly), .001);
	const double lean = .02 / ll;
	const double R2 = 1.4142135623730951;
	auto h = [&](int x, int y) {
		const int dx = std::abs(b.x - x), dy = std::abs(b.y - y);
		return (std::max(dx, dy) + (R2 - 1.0) * std::min(dx, dy)) * hw;
	};
	typedef std::pair<double, int> E;
	std::priority_queue<E, std::vector<E>, std::greater<E>> hp;
	const int ia = a.y * NW + a.x, ib = b.y * NW + b.x;
	g[ia] = 0.0;
	came[ia] = -1;
	hp.push(E(h(a.x, a.y), ia));
	while (!hp.empty()) {
		const int u = hp.top().second;
		hp.pop();
		if (shut[u]) continue;
		if (u == ib) {
			std::vector<int> st;
			for (int c = ib; c >= 0; c = came[c]) st.push_back(c);
			for (int i = int(st.size()) - 1; i >= 0; i--) out.push_back(Vector2i(st[i] % NW, st[i] / NW));
			return out;
		}
		shut[u] = 1;
		const int ux = u % NW, uy = u / NW;
		const double gu = g[u];
		const bool diag = ((ux + uy) & 1) == 0;
		for (int d = 0; d < (diag ? 8 : 4); d++) {
			const int ox = d < 4 ? AX[d][0] : DG[d - 4][0];
			const int oy = d < 4 ? AX[d][1] : DG[d - 4][1];
			const int wx = ux + ox, wy = uy + oy;
			if (wx < lx || wy < ly || wx > hx || wy > hy) continue;
			const int w = wy * NW + wx;
			if (shut[w]) continue;
			const double len = d < 4 ? 1.0 : R2;
			const Vector2i U(ux, uy), Wv(wx, wy);
			const int si = side_ix(U, Wv);
			double c;
			if (own[si]) {
				c = len * .05;
			} else {
				double dr = dear_of(U, Wv);
				if (dr < 0) {
					if (!sea_ok) continue;
					dr = sea_mul;
				}
				c = len * dr;
			}
			c += lean * std::abs(Lx * (wy - a.y) - Ly * (wx - a.x));
			const double ng = gu + c;
			if (ng < g[w]) {
				g[w] = ng;
				came[w] = u;
				hp.push(E(ng + h(wx, wy), w));
			}
		}
	}
	return out;
}

// the straight way (InfRoads.way): each step the one that brings it nearer and keeps nearest the line a → b
Array TRInfPath::way(Vector2i a, Vector2i b) const {
	Array out;
	out.push_back(a);
	const int W = sqw * 2, H = sqh * 2;
	const double Lx = b.x - a.x, Ly = b.y - a.y;
	const double ll = std::max(std::sqrt(Lx * Lx + Ly * Ly), .001);
	Vector2i c = a;
	for (int it = 0; it < 8000 && c != b; it++) {
		const double dc = std::sqrt(double((b.x - c.x) * (b.x - c.x) + (b.y - c.y) * (b.y - c.y)));
		const bool diag = ((c.x + c.y) & 1) == 0;
		double bs = INFINITY;
		Vector2i best(-1, -1);
		for (int d = 0; d < (diag ? 8 : 4); d++) {
			const Vector2i n(c.x + (d < 4 ? AX[d][0] : DG[d - 4][0]), c.y + (d < 4 ? AX[d][1] : DG[d - 4][1]));
			if (n.x < 0 || n.y < 0 || n.x > W || n.y > H) continue;
			const double dn = std::sqrt(double((b.x - n.x) * (b.x - n.x) + (b.y - n.y) * (b.y - n.y)));
			if (dn >= dc - .001) continue;
			const double sc = std::abs(Lx * (n.y - a.y) - Ly * (n.x - a.x)) / ll + dn * .01;
			if (sc < bs) {
				bs = sc;
				best = n;
			}
		}
		if (best.x < 0) break;
		c = best;
		out.push_back(c);
	}
	return out;
}

} // namespace godot
