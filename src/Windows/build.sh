#!/bin/bash
set -eu
cd "$(dirname "$0")"
tc=../toolchain
refs="$tc/build/.NETFramework/v4.8"
mkdir -p build ../../outputs
compiler=("$tc/dotnet" "$tc/tasks/netcore/bincore/csc.dll" -nologo -noconfig -nostdlib+ -deterministic+ -platform:x64 -optimize+ -codepage:65001 -win32icon:InkScreen.ico -lib:"$refs" -r:mscorlib.dll,System.dll,System.Core.dll,System.Web.Extensions.dll,System.Web.dll,System.Drawing.dll,System.Windows.Forms.dll,System.Xml.dll)
"${compiler[@]}" -target:exe -out:build/ink-reader.exe Pipe.cs Reader.cs
"${compiler[@]}" -target:winexe -win32manifest:App.manifest -out:build/InkScreen.exe Pipe.cs Ink.cs Setup.cs Native.cs
makensis -V2 Setup.nsi
