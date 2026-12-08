# .NET Package Servicing Model

It is important to understand the .NET package servicing model to ensure your use is supported and you stay up to date with security patches. You are recommended to maintain package versions as close to the supported version as possible. Being close to a supported version means that you have most or all security fixes and likely have no latent compatibility risk that could delay updates.

The .NET Team uses multiple policies for package servicing and deprecation, some of which that differ dependending on the package.

See [.NET Support](../../support.md) for more general information.

## Latest-version servicing

The default package servicing model is "latest version". The team publishes an updated package with a security and/or functionality fixes.

Support: only the latest package version is supported.

The following libraries use this servicing model:

- [Aspire](https://github.com/microsoft/aspire)
- [.NET Platform Extensions](https://github.com/dotnet/extensions)
- [ML.NET](https://github.com/dotnet/machinelearning)
- [Maintenance-packages](https://github.com/dotnet/maintenance-packages)

## Runtime-library servicing

Some packages are produced alongside .NET runtime libraries and are versioned and serviced with the corresponding .NET version band. The package and runtime library versions match. The packages may also be included in a shared framework, depending on the package and target framework. In the typical case, there will be multiple releases on the same day, like .NET 10 and 11 runtimes and .NET 10 and 11 packages for runtime-libraries. We update the packages even if they have had no fixes. That's done, in part, to make the version numbers match.

Support: the latest package version of each supported .NET version band is supported, like 10.0.latest and 11.0.latest.

If the shared framework targeted by your app includes a package's library, you only need a `PackageReference` to use a later version than the one in the framework. If the library is not included in a shared framework your app targets, you need a `PackageReference`. For example, if you are targeting `net10.0` and need to use the .NET 11 version of System.Text.Json, then you need an `11.0.x` version `PackageReference`. If you are targeting `net10.0` and only need the .NET 10 version of System.Text.Json, then you do not need a `PackageReference`. See [Package Pruning](https://devblogs.microsoft.com/dotnet/nuget-package-pruning-in-dotnet-10/) for more insight.

The advantage of using libraries supplied by the shared framework directly (no `PackageRef`) is smaller deployments and servicing being provided by the runtime, at least for apps that use framework-dependent deployments. The advantage of using a newer package version is getting access to newer functionality.

The following libraries use this servicing model:

- [.NET Runtime Packages](https://github.com/dotnet/runtime): See [.NET runtime packages](#net-runtime-packages).
- [ASP.NET Core Packages](https://github.com/dotnet/aspnetcore): Some libraries are included in the [`Microsoft.AspNetCore.App` shared framework](https://learn.microsoft.com/aspnet/core/fundamentals/target-aspnetcore#use-the-aspnet-core-shared-framework), while others, such as `Microsoft.AspNetCore.Authentication.JwtBearer` and `Microsoft.AspNetCore.SignalR.Client`, are available as separate packages.
- [Entity Framework Core Packages](https://github.com/dotnet/efcore): EF Core libraries are not included in a shared framework and are distributed as packages.

### .NET runtime packages

The following packages are built from [dotnet/runtime](https://github.com/dotnet/runtime). The lists show which shared frameworks include each library.

In .NET 10 and earlier, the `Microsoft.Extensions.*` packages listed under `Microsoft.NETCore.App` were included in `Microsoft.AspNetCore.App` instead.

#### Microsoft.NETCore.App

- [Microsoft.Extensions.Caching.Abstractions](https://www.nuget.org/packages/Microsoft.Extensions.Caching.Abstractions)
- [Microsoft.Extensions.Configuration.Abstractions](https://www.nuget.org/packages/Microsoft.Extensions.Configuration.Abstractions)
- [Microsoft.Extensions.DependencyInjection.Abstractions](https://www.nuget.org/packages/Microsoft.Extensions.DependencyInjection.Abstractions)
- [Microsoft.Extensions.Diagnostics.Abstractions](https://www.nuget.org/packages/Microsoft.Extensions.Diagnostics.Abstractions)
- [Microsoft.Extensions.FileProviders.Abstractions](https://www.nuget.org/packages/Microsoft.Extensions.FileProviders.Abstractions)
- [Microsoft.Extensions.Hosting.Abstractions](https://www.nuget.org/packages/Microsoft.Extensions.Hosting.Abstractions)
- [Microsoft.Extensions.Logging.Abstractions](https://www.nuget.org/packages/Microsoft.Extensions.Logging.Abstractions)
- [Microsoft.Extensions.Options](https://www.nuget.org/packages/Microsoft.Extensions.Options)
- [Microsoft.Extensions.Primitives](https://www.nuget.org/packages/Microsoft.Extensions.Primitives)
- [System.Collections.Immutable](https://www.nuget.org/packages/System.Collections.Immutable)
- [System.Diagnostics.DiagnosticSource](https://www.nuget.org/packages/System.Diagnostics.DiagnosticSource)
- [System.Formats.Asn1](https://www.nuget.org/packages/System.Formats.Asn1)
- [System.IO.Pipelines](https://www.nuget.org/packages/System.IO.Pipelines)
- [System.Linq.AsyncEnumerable](https://www.nuget.org/packages/System.Linq.AsyncEnumerable)
- [System.Net.Http.Json](https://www.nuget.org/packages/System.Net.Http.Json)
- [System.Net.ServerSentEvents](https://www.nuget.org/packages/System.Net.ServerSentEvents)
- [System.Reflection.Metadata](https://www.nuget.org/packages/System.Reflection.Metadata)
- [System.Runtime.Serialization.Formatters](https://www.nuget.org/packages/System.Runtime.Serialization.Formatters) (exception: the shared framework version of `BinaryFormatter` throws; [the package version is unsupported and provided for compatibility](https://learn.microsoft.com/en-us/dotnet/standard/serialization/binaryformatter-migration-guide/compatibility-package))
- [System.Text.Encoding.CodePages](https://www.nuget.org/packages/System.Text.Encoding.CodePages)
- [System.Text.Encodings.Web](https://www.nuget.org/packages/System.Text.Encodings.Web)
- [System.Text.Json](https://www.nuget.org/packages/System.Text.Json)
- [System.Threading.AccessControl](https://www.nuget.org/packages/System.Threading.AccessControl)
- [System.Threading.Channels](https://www.nuget.org/packages/System.Threading.Channels)
- [System.Threading.Tasks.Dataflow](https://www.nuget.org/packages/System.Threading.Tasks.Dataflow)

#### Microsoft.AspNetCore.App

- [Microsoft.Extensions.Caching.Memory](https://www.nuget.org/packages/Microsoft.Extensions.Caching.Memory)
- [Microsoft.Extensions.Configuration](https://www.nuget.org/packages/Microsoft.Extensions.Configuration)
- [Microsoft.Extensions.Configuration.Binder](https://www.nuget.org/packages/Microsoft.Extensions.Configuration.Binder)
- [Microsoft.Extensions.Configuration.CommandLine](https://www.nuget.org/packages/Microsoft.Extensions.Configuration.CommandLine)
- [Microsoft.Extensions.Configuration.EnvironmentVariables](https://www.nuget.org/packages/Microsoft.Extensions.Configuration.EnvironmentVariables)
- [Microsoft.Extensions.Configuration.FileExtensions](https://www.nuget.org/packages/Microsoft.Extensions.Configuration.FileExtensions)
- [Microsoft.Extensions.Configuration.Ini](https://www.nuget.org/packages/Microsoft.Extensions.Configuration.Ini)
- [Microsoft.Extensions.Configuration.Json](https://www.nuget.org/packages/Microsoft.Extensions.Configuration.Json)
- [Microsoft.Extensions.Configuration.UserSecrets](https://www.nuget.org/packages/Microsoft.Extensions.Configuration.UserSecrets)
- [Microsoft.Extensions.Configuration.Xml](https://www.nuget.org/packages/Microsoft.Extensions.Configuration.Xml)
- [Microsoft.Extensions.DependencyInjection](https://www.nuget.org/packages/Microsoft.Extensions.DependencyInjection)
- [Microsoft.Extensions.Diagnostics](https://www.nuget.org/packages/Microsoft.Extensions.Diagnostics)
- [Microsoft.Extensions.FileProviders.Composite](https://www.nuget.org/packages/Microsoft.Extensions.FileProviders.Composite)
- [Microsoft.Extensions.FileProviders.Physical](https://www.nuget.org/packages/Microsoft.Extensions.FileProviders.Physical)
- [Microsoft.Extensions.FileSystemGlobbing](https://www.nuget.org/packages/Microsoft.Extensions.FileSystemGlobbing)
- [Microsoft.Extensions.Hosting](https://www.nuget.org/packages/Microsoft.Extensions.Hosting)
- [Microsoft.Extensions.Http](https://www.nuget.org/packages/Microsoft.Extensions.Http)
- [Microsoft.Extensions.Logging](https://www.nuget.org/packages/Microsoft.Extensions.Logging)
- [Microsoft.Extensions.Logging.Configuration](https://www.nuget.org/packages/Microsoft.Extensions.Logging.Configuration)
- [Microsoft.Extensions.Logging.Console](https://www.nuget.org/packages/Microsoft.Extensions.Logging.Console)
- [Microsoft.Extensions.Logging.Debug](https://www.nuget.org/packages/Microsoft.Extensions.Logging.Debug)
- [Microsoft.Extensions.Logging.EventLog](https://www.nuget.org/packages/Microsoft.Extensions.Logging.EventLog)
- [Microsoft.Extensions.Logging.EventSource](https://www.nuget.org/packages/Microsoft.Extensions.Logging.EventSource)
- [Microsoft.Extensions.Logging.TraceSource](https://www.nuget.org/packages/Microsoft.Extensions.Logging.TraceSource)
- [Microsoft.Extensions.Options.ConfigurationExtensions](https://www.nuget.org/packages/Microsoft.Extensions.Options.ConfigurationExtensions)
- [Microsoft.Extensions.Options.DataAnnotations](https://www.nuget.org/packages/Microsoft.Extensions.Options.DataAnnotations)
- [System.Diagnostics.EventLog](https://www.nuget.org/packages/System.Diagnostics.EventLog) (also in Microsoft.WindowsDesktop.App)
- [System.Formats.Cbor](https://www.nuget.org/packages/System.Formats.Cbor)
- [System.Security.Cryptography.Pkcs](https://www.nuget.org/packages/System.Security.Cryptography.Pkcs) (also in Microsoft.WindowsDesktop.App)
- [System.Security.Cryptography.Xml](https://www.nuget.org/packages/System.Security.Cryptography.Xml) (also in Microsoft.WindowsDesktop.App)
- [System.Threading.RateLimiting](https://www.nuget.org/packages/System.Threading.RateLimiting)

#### Microsoft.WindowsDesktop.App

- [Microsoft.Win32.Registry.AccessControl](https://www.nuget.org/packages/Microsoft.Win32.Registry.AccessControl)
- [Microsoft.Win32.SystemEvents](https://www.nuget.org/packages/Microsoft.Win32.SystemEvents)
- [System.CodeDom](https://www.nuget.org/packages/System.CodeDom)
- [System.Configuration.ConfigurationManager](https://www.nuget.org/packages/System.Configuration.ConfigurationManager)
- [System.Diagnostics.PerformanceCounter](https://www.nuget.org/packages/System.Diagnostics.PerformanceCounter)
- [System.DirectoryServices](https://www.nuget.org/packages/System.DirectoryServices)
- [System.Formats.Nrbf](https://www.nuget.org/packages/System.Formats.Nrbf)
- [System.IO.Packaging](https://www.nuget.org/packages/System.IO.Packaging)
- [System.Resources.Extensions](https://www.nuget.org/packages/System.Resources.Extensions)
- [System.Security.Cryptography.ProtectedData](https://www.nuget.org/packages/System.Security.Cryptography.ProtectedData)
- [System.Security.Permissions](https://www.nuget.org/packages/System.Security.Permissions)
- [System.Windows.Extensions](https://www.nuget.org/packages/System.Windows.Extensions)

#### No shared framework

 The listed `Microsoft.Bcl.*` package assemblies are not included in shared frameworks, but provide compatibility backports of APIs available in newer frameworks. The newer frameworks do not need a `PackageReference` to use those APIs.

- [Microsoft.Bcl.AsyncInterfaces](https://www.nuget.org/packages/Microsoft.Bcl.AsyncInterfaces)
- [Microsoft.Bcl.Cryptography](https://www.nuget.org/packages/Microsoft.Bcl.Cryptography)
- [Microsoft.Bcl.Memory](https://www.nuget.org/packages/Microsoft.Bcl.Memory)
- [Microsoft.Bcl.Numerics](https://www.nuget.org/packages/Microsoft.Bcl.Numerics)
- [Microsoft.Bcl.TimeProvider](https://www.nuget.org/packages/Microsoft.Bcl.TimeProvider)
- [Microsoft.Extensions.DependencyInjection.Specification.Tests](https://www.nuget.org/packages/Microsoft.Extensions.DependencyInjection.Specification.Tests)
- [Microsoft.Extensions.DependencyModel](https://www.nuget.org/packages/Microsoft.Extensions.DependencyModel)
- [Microsoft.Extensions.Hosting.Systemd](https://www.nuget.org/packages/Microsoft.Extensions.Hosting.Systemd)
- [Microsoft.Extensions.Hosting.WindowsServices](https://www.nuget.org/packages/Microsoft.Extensions.Hosting.WindowsServices)
- [Microsoft.NET.WebAssembly.Threading](https://www.nuget.org/packages/Microsoft.NET.WebAssembly.Threading)
- [Microsoft.XmlSerializer.Generator](https://www.nuget.org/packages/Microsoft.XmlSerializer.Generator)
- [System.ComponentModel.Composition](https://www.nuget.org/packages/System.ComponentModel.Composition)
- [System.ComponentModel.Composition.Registration](https://www.nuget.org/packages/System.ComponentModel.Composition.Registration)
- [System.Composition](https://www.nuget.org/packages/System.Composition)
- [System.Composition.AttributedModel](https://www.nuget.org/packages/System.Composition.AttributedModel)
- [System.Composition.Convention](https://www.nuget.org/packages/System.Composition.Convention)
- [System.Composition.Hosting](https://www.nuget.org/packages/System.Composition.Hosting)
- [System.Composition.Runtime](https://www.nuget.org/packages/System.Composition.Runtime)
- [System.Composition.TypedParts](https://www.nuget.org/packages/System.Composition.TypedParts)
- [System.Data.Odbc](https://www.nuget.org/packages/System.Data.Odbc)
- [System.Data.OleDb](https://www.nuget.org/packages/System.Data.OleDb)
- [System.DirectoryServices.AccountManagement](https://www.nuget.org/packages/System.DirectoryServices.AccountManagement)
- [System.DirectoryServices.Protocols](https://www.nuget.org/packages/System.DirectoryServices.Protocols)
- [System.IO.Hashing](https://www.nuget.org/packages/System.IO.Hashing)
- [System.IO.Ports](https://www.nuget.org/packages/System.IO.Ports)
- [System.Management](https://www.nuget.org/packages/System.Management)
- [System.Memory.Data](https://www.nuget.org/packages/System.Memory.Data)
- [System.Net.Http.WinHttpHandler](https://www.nuget.org/packages/System.Net.Http.WinHttpHandler)
- [System.Numerics.Tensors](https://www.nuget.org/packages/System.Numerics.Tensors)
- [System.Reflection.Context](https://www.nuget.org/packages/System.Reflection.Context)
- [System.Reflection.MetadataLoadContext](https://www.nuget.org/packages/System.Reflection.MetadataLoadContext)
- [System.Runtime.Caching](https://www.nuget.org/packages/System.Runtime.Caching)
- [System.Runtime.Serialization.Schema](https://www.nuget.org/packages/System.Runtime.Serialization.Schema)
- [System.Security.Cryptography.Cose](https://www.nuget.org/packages/System.Security.Cryptography.Cose)
- [System.ServiceModel.Syndication](https://www.nuget.org/packages/System.ServiceModel.Syndication)
- [System.ServiceProcess.ServiceController](https://www.nuget.org/packages/System.ServiceProcess.ServiceController)
- [System.Speech](https://www.nuget.org/packages/System.Speech)

## Support

Users must be on the latest patch version of the package to be supported, per the policies above.

## Compatibility

Packages will support a given set of .NET versions until .NET version EOL. A package will not drop support for a .NET version that is in support. After that point, a new version of a package may drop support for a given target framework, which could cause a build or runtime break for an out-of-support .NET version.

Some packages support [.NET Standard](https://learn.microsoft.com/dotnet/standard/net-standard). This does not mean that all possible .NET Standard targets are supported or that an implementation is provided. Instead, it means that the package exposes a .NET Standard compatible API and provides implementations for in-support .NET versions and operating systems.

You may see this warning:

```bash
...\.nuget\packages\system.diagnostics.diagnosticsource\11.0.0\buildTransitive\netcoreapp2.0\System.Diagnostics.DiagnosticSource.targets(4,5): warning System.Diagnostics.DiagnosticSource 11.0.0 doesn't support net9.0 and has not been tested with it. Consider upgrading your TargetFramework to net10.0 or later. You may also set <SuppressTfmSupportBuildWarnings>true</SuppressTfmSupportBuildWarnings> in the project file to ignore this warning and attempt to run in this unsupported configuration at your own risk.
```

That warnings means that a new package is incompatible with your environment. If you see it, you are recommend to upgrade your app to a later .NET version, as recommended in example warning. If you cannot upgrade, you may need to pin a package to a previous version. You might need to do this because you are using an EOL runtime. The incompatibility might be in the dependency of a package developed by another maintainer. This option isn't guidance but offered as a workaround. Doing that would mean you are no longer in a supported state or receiving security updates.

## End of Life

.NET packages are no longer supported when either of the following occurs:

- A new patch version of the package is available.
- The package exclusively includes implementations for out-of-support .NET versions.

Nuget.org includes [version](https://www.nuget.org/packages/System.Text.Json/#versions-body-tab) and [supported framework](https://www.nuget.org/packages/System.Text.Json/#supportedframeworks-body-tab) information that can be used to determine support status for packages.

It is important to avoid using packages that are no longer maintained. They may be missing security patches for known vulnerabilities.
