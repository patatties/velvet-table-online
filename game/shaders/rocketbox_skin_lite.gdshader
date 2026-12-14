shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;
// Lichte variant voor de grafische kwaliteit Laag: geen normal map en geen subsurface scattering.
#define LITE
#include "rocketbox_common.gdshaderinc"
