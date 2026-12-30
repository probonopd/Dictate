/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause
 *
 * Dictate.exe at the top of the Windows download: starts the application
 * with the one thing the tree needs from its environment, its Tools folder
 * on the PATH (DLLs, gdnc and ffmpeg are there).
 */

#include <windows.h>
#include <wchar.h>
#include <stdlib.h>

static void
__attribute__((noreturn)) fail(const wchar_t *what)
{
  MessageBoxW(NULL, what, L"Dictate", MB_ICONERROR);
  ExitProcess(1);
}

int WINAPI
wWinMain(HINSTANCE inst, HINSTANCE prev, PWSTR arguments, int show)
{
  static wchar_t dir[32768], path[32768], tools[32768], app[32768], line[65536];
  STARTUPINFOW si = { sizeof si };
  PROCESS_INFORMATION pi;
  wchar_t *slash;
  DWORD n;

  (void)inst;
  (void)prev;
  (void)show;
  if (GetModuleFileNameW(NULL, dir, 32768) == 0
      || (slash = wcsrchr(dir, L'\\')) == NULL)
    {
      fail(L"The folder of Dictate could not be found.");
    }
  *slash = L'\0';
  n = GetEnvironmentVariableW(L"PATH", path, 32768);
  if (n >= 32768
      || _snwprintf(tools, 32767, L"%ls\\Library\\Tools;%ls", dir, path) < 0
      || _snwprintf(app, 32767, L"%ls\\Applications\\Dictate.app\\Dictate.exe", dir) < 0
      || _snwprintf(line, 65535, L"\"%ls\" %ls", app, arguments) < 0)
    {
      fail(L"The PATH is too long.");
    }
  SetEnvironmentVariableW(L"PATH", tools);
  if (!CreateProcessW(app, line, NULL, NULL, FALSE, 0, NULL, NULL, &si, &pi))
    {
      fail(L"Dictate.app is missing. Unpack the whole download first.");
    }
  CloseHandle(pi.hThread);
  CloseHandle(pi.hProcess);
  return 0;
}
