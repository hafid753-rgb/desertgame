// The way something has just gone, its newest point last (path_sheet.gd). The
// sheets along it get their shape here, in vertex(): VERTEX = (point, 0..1
// across, side).
uniform vec4 u_where[96];      // place, when
uniform vec4 u_side[96];       // outwards, how much
uniform vec4 u_way[96];        // heading, how hard it turns
uniform vec4 u_more[96];       // speed, width, metres gone, is there a sheet at all
uniform int u_count = 0;
uniform float u_now = 0.0;
uniform float u_life = 1.0;
uniform float u_soft = 0.2;    // m over which it begins behind him

int point(float row) {
	return clamp(int(row + 0.001), 0, max(u_count - 1, 0));
}

// 0 new … 1 gone
float age_of(int i) {
	return clamp((u_now - u_where[i].w) / u_life, 0.0, 1.0);
}

// 0 at him … 1 a little way behind him; 0 where there is no sheet
float begun(int i) {
	return clamp((u_more[max(u_count - 1, 0)].z - u_more[i].z) / u_soft, 0.0, 1.0) * u_more[i].w;
}
