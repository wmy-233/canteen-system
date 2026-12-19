package com.canteen.vo;

import lombok.Data;

import java.math.BigDecimal;

@Data
public class UserProfileVO {
    private Long id;
    private String username;
    private String nickname;
    private String phone;
    private String avatar;
    private BigDecimal balance;
    private String role;
}
