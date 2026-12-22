#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p ../toolchain
cd ../toolchain
curl -fsSL -o refs.zip https://api.nuget.org/v3-flatcontainer/microsoft.netframework.referenceassemblies.net48/1.0.3/microsoft.netframework.referenceassemblies.net48.1.0.3.nupkg
unzip -qo refs.zip 'build/.NETFramework/v4.8/*'
curl -fsSL -o roslyn.zip https://api.nuget.org/v3-flatcontainer/microsoft.net.compilers.toolset/4.11.0/microsoft.net.compilers.toolset.4.11.0.nupkg
unzip -qo roslyn.zip 'tasks/netcore/bincore/*'
curl -fsSL -o runtime.tar.gz https://builds.dotnet.microsoft.com/dotnet/Runtime/8.0.19/dotnet-runtime-8.0.19-osx-arm64.tar.gz
tar xzf runtime.tar.gz
