# Grimoire Integrated Beta 39.2

Build 66 fixes the ambiguous `.zero` diagnostic reported by Swift Playgrounds in DomainCanvas. Three calls now pass `CGPoint.zero` explicitly. They convert point origins for linked-object focus and brush input scaling.

The app sources and package passed Swift parsing on Linux. The 109 domain regression checks passed again. Native Swift Playgrounds compilation remains to be verified on iPad.
