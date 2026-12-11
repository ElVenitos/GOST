using System.Reflection;

// Single source of truth for the product version. GOST.Version reads it at runtime,
// and the GUI footer is set from the same value, so they can never drift apart.
[assembly: AssemblyVersion("1.0.3")]
[assembly: AssemblyFileVersion("1.0.3")]