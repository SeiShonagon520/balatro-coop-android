return function(C)
    C.release_config = {
        balatro = "1.0.1o-FULL",
        love = "11.5",
        recommended_profile = "legacy",
        compatibility = {steamodded = {minimum = "26.829.0", supported_through = "26.1002.0"}, lovely = {minimum = "0.9.0", supported_through = "0.10.0"}, known_incompatible = {}},
        profiles = {
            {id = "legacy", steamodded = "26.829.0", lovely = "0.9.0", status = "VERIFIED"},
            {id = "modern", steamodded = "26.1002.0", lovely = "0.10.0", status = "SUPPORTED"},
        },
    }
end
