# Stages of loading (so far):

TAL loades in 5 distinct stages. In every next stage, packages gain more access to "features" of TAL, as we're later in the load process (as we can't use tools we haven't bootstrapped/created yet). So for this purpose, every next level has all the "allowed" features of the previous one, aka, a strict superset of the previous.

Another thing is that if a package's stage is the maximum of the stage of its dependants (so if we're a dependency of a stage 2 package, we will be downgraded to at least stage 2).

## Stage 1 - `Pre-package`

In this stage, we need to load the code that loads. This must be minimized as much as possible. So far, only 5 packages are loaded during this stage, mainly `tal.package`. Code here should be very careful of the primitives it uses and should mostly rely on language features.

## Stage 2 - `Pre-compiler`

We may now use `requre` and, by proxy, any other TAL package. However, try not to "overimport", as you lower the stage of required packages.

Lowering the stage to `2` will have to be justified, as there is almost no good reason to do something before the compiler is loaded.

## Stage 3 - `Pre-globals`

We now have our compiler, so we may use our language features. However, our globals are still not accessible to us. You still need to import packages instead of using the globals directly. In most cases, this may be done without worries, but the executed code from said package must not rely on globals.

## Stage 4 - `Ready`

This is the stage in which most code will run, here, everything is allowed :)


