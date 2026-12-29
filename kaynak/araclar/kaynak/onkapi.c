// mesazink.dll: Windows'un yükledigi OpenGL sürücüsü. Bütün çagrilari mesazinkgl.dll'e (Mesa) geçirir.
// Vulkan sürücüsü beklerken uyudugu için kaba zamanlayicida (15,6 ms) her kare en az bir adim bekler; burada adim 1 ms yapilir.
#include <windows.h>
LONG NTAPI NtSetTimerResolution(ULONG, BOOLEAN, PULONG);
BOOL WINAPI DllMain(HINSTANCE h, DWORD n, void *y) { ULONG s; if (n == DLL_PROCESS_ATTACH) NtSetTimerResolution(10000, TRUE, &s); return TRUE; }
