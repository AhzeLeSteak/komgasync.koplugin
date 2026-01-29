return function(serie_id)
    return {
        condition = {
            allOf = {
                {
                    anyOf = {
                        {
                            seriesId = {
                                operator = "is",
                                value = serie_id
                            }
                        }
                    }
                },
                {
                    anyOf = {
                        {
                            readStatus = {
                                operator = "is",
                                value = "IN_PROGRESS"
                            }
                        },
                        {
                            readStatus = {
                                operator = "is",
                                value = "UNREAD"
                            }
                        }
                    }
                }
            }
        }
    }
end
