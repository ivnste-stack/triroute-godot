// TRInfPath: «Інфраструктура»'s way search on the lattice of half-squares (InfRoads.route in C++). The line under
// the pointer is searched again every frame, so the search must take well under a millisecond.
#pragma once
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/packed_float32_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_int64_array.hpp>
#include <godot_cpp/variant/vector2i.hpp>

#include <vector>

namespace godot {

class TRInfPath : public RefCounted {
	GDCLASS(TRInfPath, RefCounted)

	int sqw = 0, sqh = 0;              // the board in squares; the nodes 0 … sqw·2, 0 … sqh·2
	std::vector<int32_t> sqd;          // a square's diagonal (PolProd.tri_at)
	std::vector<float> tdear;          // a triangle's dearness: 1 the plain … the mountains; < 0 the sea
	std::vector<uint8_t> own;          // a side (side_ix) of the kind searched for: along them almost free
	std::vector<float> sdear;          // a side's dearness once worked out (NaN: not yet)
	std::vector<double> g;
	std::vector<int32_t> came;
	std::vector<uint8_t> shut;

	int tri_at(double fx_, double fy_) const;
	int side_ix(Vector2i a, Vector2i b) const;   // a side as a place in own / sdear: its lower end's, 4 a node
	double dear_of(Vector2i a, Vector2i b);

protected:
	static void _bind_methods();

public:
	void setup(int p_sqw, int p_sqh, const PackedInt32Array &p_sqd, const PackedFloat32Array &p_tdear);
	void set_own(const PackedInt64Array &keys);
	static int64_t side_key(Vector2i a, Vector2i b);
	double dear(Vector2i a, Vector2i b) const;   // a side's dearness (InfRoads._ground): < 0 the sea
	Array route(Vector2i a, Vector2i b, bool sea_ok, double sea_mul, int margin, double hw) ;
	Array way(Vector2i a, Vector2i b) const;
};

} // namespace godot
