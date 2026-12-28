// 用 D3D9 执行 render.py 准备好的绘制指令（run.txt），和 MTA 画 2D 的方式一致。在 wine 里运行
#include <windows.h>
#include <d3dcompiler.h>
#include <d3d9.h>
#include <d3dx9.h>
#include <math.h>
#include <stdio.h>
#include <string>
#include <map>
#include <sstream>
#include <fstream>
#include <vector>
#include <set>
using namespace std;
struct Tex { IDirect3DTexture9* t; int w, h; bool rt; };
struct Fx { ID3DXEffect* x; };
struct V { float x, y, z; DWORD c; float u, v; };
static map<int, Tex> tex;
static map<int, Fx> fx;
static IDirect3DDevice9* dev;
static int target = 0;
static set<string> warned;
#define DIE(...) { printf(__VA_ARGS__); printf("\n"); fflush(stdout); exit(1); }
static void warn(const string& s) { if (warned.insert(s).second) printf("警告：%s\n", s.c_str()); }
static wstring W(const string& s) { return wstring(s.begin(), s.end()); }

static void makeTarget(int id, int w, int h) {
	IDirect3DTexture9* t;
	if (FAILED(dev->CreateTexture(w, h, 1, D3DUSAGE_RENDERTARGET, D3DFMT_A8R8G8B8, D3DPOOL_DEFAULT, &t, 0))) DIE("rt %d %dx%d", id, w, h);
	IDirect3DSurface9* s; t->GetSurfaceLevel(0, &s); dev->ColorFill(s, 0, 0); s->Release();
	tex[id] = {t, w, h, true};
}
static void setTarget(int id) {
	if (!tex.count(id)) { warn("没有画布 " + to_string(id)); id = 0; }
	target = id;
	IDirect3DSurface9* s; tex[id].t->GetSurfaceLevel(0, &s); dev->SetRenderTarget(0, s); s->Release();
	D3DXMATRIX I, P; D3DXMatrixIdentity(&I); D3DXMatrixOrthoOffCenterLH(&P, 0, tex[id].w, tex[id].h, 0, 0, 1);
	dev->SetTransform(D3DTS_WORLD, &I); dev->SetTransform(D3DTS_VIEW, &I); dev->SetTransform(D3DTS_PROJECTION, &P);
}
static void setBlend(const string& m) {
	bool rt = target != 0;
	auto R = [&](D3DRENDERSTATETYPE s, DWORD v) { dev->SetRenderState(s, v); };
	R(D3DRS_LIGHTING, 0); R(D3DRS_CULLMODE, D3DCULL_NONE); R(D3DRS_ZENABLE, 0); R(D3DRS_ALPHATESTENABLE, m != "overwrite"); R(D3DRS_ALPHAREF, 1); R(D3DRS_ALPHAFUNC, D3DCMP_GREATEREQUAL); R(D3DRS_BLENDOP, D3DBLENDOP_ADD);
	R(D3DRS_ALPHABLENDENABLE, m != "overwrite"); R(D3DRS_SEPARATEALPHABLENDENABLE, 0); R(D3DRS_COLORWRITEENABLE, 15);
	if (m == "blend") { R(D3DRS_SRCBLEND, D3DBLEND_SRCALPHA); R(D3DRS_DESTBLEND, D3DBLEND_INVSRCALPHA); if (rt) { R(D3DRS_SEPARATEALPHABLENDENABLE, 1); R(D3DRS_SRCBLENDALPHA, D3DBLEND_ONE); R(D3DRS_DESTBLENDALPHA, D3DBLEND_INVSRCALPHA); } }
	else { R(D3DRS_SRCBLEND, D3DBLEND_ONE); R(D3DRS_DESTBLEND, D3DBLEND_INVSRCALPHA); }
	for (int i = 0; i < 2; i++) { dev->SetSamplerState(i, D3DSAMP_MINFILTER, D3DTEXF_LINEAR); dev->SetSamplerState(i, D3DSAMP_MAGFILTER, D3DTEXF_LINEAR); dev->SetSamplerState(i, D3DSAMP_MIPFILTER, D3DTEXF_LINEAR); }
	dev->SetTextureStageState(0, D3DTSS_COLOROP, D3DTOP_MODULATE); dev->SetTextureStageState(0, D3DTSS_COLORARG1, D3DTA_TEXTURE); dev->SetTextureStageState(0, D3DTSS_COLORARG2, D3DTA_DIFFUSE);
	dev->SetTextureStageState(0, D3DTSS_ALPHAOP, D3DTOP_MODULATE); dev->SetTextureStageState(0, D3DTSS_ALPHAARG1, D3DTA_TEXTURE); dev->SetTextureStageState(0, D3DTSS_ALPHAARG2, D3DTA_DIFFUSE);
	if (m == "modulate_add") { dev->SetTextureStageState(0, D3DTSS_COLOROP, D3DTOP_MODULATE); dev->SetTextureStageState(1, D3DTSS_COLOROP, D3DTOP_MODULATE); dev->SetTextureStageState(1, D3DTSS_COLORARG1, D3DTA_CURRENT); dev->SetTextureStageState(1, D3DTSS_COLORARG2, D3DTA_CURRENT | D3DTA_ALPHAREPLICATE); dev->SetTextureStageState(1, D3DTSS_ALPHAOP, D3DTOP_SELECTARG1); dev->SetTextureStageState(1, D3DTSS_ALPHAARG1, D3DTA_CURRENT); }
	else { dev->SetTextureStageState(1, D3DTSS_COLOROP, D3DTOP_DISABLE); dev->SetTextureStageState(1, D3DTSS_ALPHAOP, D3DTOP_DISABLE); }
}
static void address(int mode) { for (int i = 0; i < 2; i++) { dev->SetSamplerState(i, D3DSAMP_ADDRESSU, mode); dev->SetSamplerState(i, D3DSAMP_ADDRESSV, mode); } }

int main(int n, char** a) {
	IDirect3D9* d = Direct3DCreate9(D3D_SDK_VERSION); if (!d) DIE("no d3d9");
	HWND w = CreateWindowA("STATIC", "x", WS_OVERLAPPEDWINDOW, 0, 0, 64, 64, 0, 0, 0, 0);
	D3DPRESENT_PARAMETERS p = {}; p.Windowed = 1; p.SwapEffect = D3DSWAPEFFECT_DISCARD; p.BackBufferFormat = D3DFMT_A8R8G8B8; p.BackBufferWidth = 64; p.BackBufferHeight = 64;
	if (FAILED(d->CreateDevice(0, D3DDEVTYPE_HAL, w, D3DCREATE_HARDWARE_VERTEXPROCESSING, &p, &dev))) DIE("device");
	ifstream in(a[1]); string line, mode = "blend"; Fx* current = 0; int edge = 3;
	dev->BeginScene();
	auto draw = [&](D3DPRIMITIVETYPE type, int count, V* v, int texture, int shader) {
		dev->SetFVF(D3DFVF_XYZ | D3DFVF_DIFFUSE | D3DFVF_TEX1);
		address(edge);
		if (shader) {
			ID3DXEffect* x = fx[shader].x; if (!x) return;
			D3DXMATRIX I, P; dev->GetTransform(D3DTS_PROJECTION, &P); D3DXMatrixIdentity(&I);
			for (auto m : {"WORLD", "VIEW", "WORLDVIEW"}) { D3DXHANDLE g = x->GetParameterBySemantic(0, m); if (g) x->SetMatrix(g, &I); }
			for (auto m : {"PROJECTION", "WORLDVIEWPROJECTION", "VIEWPROJECTION"}) { D3DXHANDLE g = x->GetParameterBySemantic(0, m); if (g) x->SetMatrix(g, &P); }
			for (auto m : {"gWorld", "gView", "gWorldView"}) { D3DXHANDLE g = x->GetParameterByName(0, m); if (g) x->SetMatrix(g, &I); }
			for (auto m : {"gProjection", "gWorldViewProjection", "gViewProjection"}) { D3DXHANDLE g = x->GetParameterByName(0, m); if (g) x->SetMatrix(g, &P); }
			UINT np; x->Begin(&np, 0);
			for (UINT i = 0; i < np; i++) { x->BeginPass(i); dev->DrawPrimitiveUP(type, count, v, sizeof(V)); x->EndPass(); }
			x->End(); dev->SetVertexShader(0); dev->SetPixelShader(0);
		} else {
			if (texture && !tex.count(texture)) { warn("没有纹理 " + to_string(texture)); return; }
			dev->SetTexture(0, texture ? tex[texture].t : 0);
			dev->DrawPrimitiveUP(type, count, v, sizeof(V));
		}
		dev->SetTexture(0, 0);
	};
	int lineNo = 0;
	while (getline(in, line)) {
		lineNo++;
		stringstream s(line); string cmd; if (!(s >> cmd)) continue;
		if (cmd == "tex") {
			int id; string f; s >> id >> f; FILE* q = fopen(f.c_str(), "rb"); if (!q) DIE("tex %s", f.c_str());
			int z[2]; fread(z, 4, 2, q); IDirect3DTexture9* t;
			if (FAILED(dev->CreateTexture(z[0], z[1], 0, 0, D3DFMT_A8R8G8B8, D3DPOOL_MANAGED, &t, 0))) DIE("tex %dx%d", z[0], z[1]);
			D3DLOCKED_RECT r; t->LockRect(0, &r, 0, 0); for (int y = 0; y < z[1]; y++) fread((BYTE*)r.pBits + y * r.Pitch, 4, z[0], q); t->UnlockRect(0); fclose(q);
			D3DXFilterTexture(t, 0, 0, D3DX_DEFAULT); tex[id] = {t, z[0], z[1], false};
		} else if (cmd == "free") { int id; s >> id; if (tex.count(id)) { tex[id].t->Release(); tex.erase(id); } }
		else if (cmd == "rt") { int id, W_, H; s >> id >> W_ >> H; if (tex.count(id)) { tex[id].t->Release(); tex.erase(id); } makeTarget(id, W_, H); }
		else if (cmd == "fx") {
			int id; string f; s >> id >> f; ID3DBlob *c = 0, *e = 0;
			HRESULT h = D3DCompileFromFile(W(f).c_str(), 0, D3D_COMPILE_STANDARD_FILE_INCLUDE, "", "fx_2_0", 0, 0, &c, &e);
			if (FAILED(h)) { printf("警告：着色器 %d 编译失败 %s\n", id, e ? (char*)e->GetBufferPointer() : "?"); fx[id] = {0}; continue; }
			ID3DXEffect* x = 0; ID3DXBuffer* b = 0;
			if (FAILED(D3DXCreateEffect(dev, c->GetBufferPointer(), c->GetBufferSize(), 0, 0, 0, 0, &x, &b))) { printf("警告：着色器 %d 载入失败\n", id); fx[id] = {0}; continue; }
			D3DXHANDLE t = 0; x->FindNextValidTechnique(0, &t); x->SetTechnique(t); fx[id] = {x};
		} else if (cmd == "set") {
			int id; string k, kind; s >> id >> k >> kind; ID3DXEffect* x = fx[id].x; if (!x) continue;
			D3DXHANDLE g = x->GetParameterByName(0, k.c_str()); if (!g) continue;
			if (kind == "t") { int t; s >> t; if (tex.count(t)) x->SetTexture(g, tex[t].t); else warn("着色器用了不存在的纹理 " + to_string(t)); }
			else { vector<float> q; float v; while (s >> v) q.push_back(v); D3DXPARAMETER_DESC pd; x->GetParameterDesc(g, &pd);
				if (pd.Class == D3DXPC_MATRIX_ROWS || pd.Class == D3DXPC_MATRIX_COLUMNS) { q.resize(16); x->SetMatrix(g, (D3DXMATRIX*)q.data()); }
				else if (pd.Elements > 1) x->SetFloatArray(g, q.data(), q.size());
				else if (pd.Type == D3DXPT_BOOL) x->SetBool(g, q[0] != 0);
				else if (pd.Type == D3DXPT_INT) x->SetInt(g, (int)q[0]);
				else if (pd.Class == D3DXPC_SCALAR) x->SetFloat(g, q[0]);
				else { q.resize(4); x->SetVector(g, (D3DXVECTOR4*)q.data()); } }
		} else if (cmd == "target") { int id; s >> id; setTarget(id); setBlend(mode); }
		else if (cmd == "blend") { s >> mode; setBlend(mode); }
		else if (cmd == "edge") { s >> edge; }
		else if (cmd == "clear") { dev->Clear(0, 0, D3DCLEAR_TARGET, 0, 1, 0); }
		else if (cmd == "fill") { DWORD c; s >> hex >> c >> dec; dev->Clear(0, 0, D3DCLEAR_TARGET, c, 1, 0); }
		else if (cmd == "quad") {		// quad 纹理 着色器 颜色 x y w h u v uw vh 旋转 中心x 中心y
			int t, sh; DWORD c; float x, y, W_, H, u, v, uw, vh, rot, cx, cy; s >> t >> sh >> hex >> c >> dec >> x >> y >> W_ >> H >> u >> v >> uw >> vh >> rot >> cx >> cy;
			V q[4] = {{x, y, 0, c, u, v}, {x + W_, y, 0, c, u + uw, v}, {x, y + H, 0, c, u, v + vh}, {x + W_, y + H, 0, c, u + uw, v + vh}};
			if (rot) { float r = rot * 3.14159265f / 180, X = x + W_ / 2 + cx, Y = y + H / 2 + cy; for (auto& i : q) { float dx = i.x - X, dy = i.y - Y; i.x = X + dx * cosf(r) - dy * sinf(r); i.y = Y + dx * sinf(r) + dy * cosf(r); } }
			for (auto& i : q) { i.x -= .5f; i.y -= .5f; }
			setBlend(mode); draw(D3DPT_TRIANGLESTRIP, 2, q, t, sh);
		} else if (cmd == "prim") {		// prim 类型 纹理 着色器 数量 (x y 颜色 u v)…
			int type, t, sh, count; s >> type >> t >> sh >> count; vector<V> q(count);
			for (auto& i : q) { DWORD c; s >> i.x >> i.y >> hex >> c >> dec >> i.u >> i.v; i.c = c; i.z = 0; i.x -= .5f; i.y -= .5f; }
			int prims = type == 4 ? count / 3 : type == 5 || type == 6 ? count - 2 : type == 2 ? count / 2 : type == 3 ? count - 1 : count;
			setBlend(mode); draw((D3DPRIMITIVETYPE)type, prims, q.data(), t, sh);
		} else if (cmd == "copy") { int id; s >> id; IDirect3DSurface9 *from, *to; tex[0].t->GetSurfaceLevel(0, &from); tex[id].t->GetSurfaceLevel(0, &to); dev->StretchRect(from, 0, to, 0, D3DTEXF_LINEAR); from->Release(); to->Release(); }
		else if (cmd == "save") {
			int id; string f; s >> id >> f; IDirect3DSurface9 *q, *m; tex[id].t->GetSurfaceLevel(0, &q); dev->CreateOffscreenPlainSurface(tex[id].w, tex[id].h, D3DFMT_A8R8G8B8, D3DPOOL_SYSTEMMEM, &m, 0);
			if (FAILED(dev->GetRenderTargetData(q, m))) DIE("read"); D3DLOCKED_RECT r; m->LockRect(&r, 0, 0); FILE* o = fopen(f.c_str(), "wb"); int z[2] = {tex[id].w, tex[id].h}; fwrite(z, 4, 2, o);
			for (int y = 0; y < z[1]; y++) fwrite((BYTE*)r.pBits + y * r.Pitch, 4, z[0], o); fclose(o); m->UnlockRect(); m->Release(); q->Release();
		} else warn("不认识的指令 " + cmd);
	}
	dev->EndScene(); printf("ok %d\n", lineNo); return 0;
}
