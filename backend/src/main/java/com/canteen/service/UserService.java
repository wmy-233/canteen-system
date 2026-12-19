package com.canteen.service;

import com.canteen.dto.ChangePasswordDTO;
import com.canteen.dto.LoginRequest;
import com.canteen.dto.RegisterRequest;
import com.canteen.dto.UpdateProfileDTO;
import com.canteen.vo.LoginResponse;
import com.canteen.vo.UserProfileVO;

public interface UserService {

    LoginResponse register(RegisterRequest request);

    LoginResponse registerMerchant(com.canteen.dto.RegisterMerchantRequest request);

    LoginResponse login(LoginRequest request);

    UserProfileVO profile();

    UserProfileVO updateProfile(UpdateProfileDTO dto);

    void changePassword(ChangePasswordDTO dto);
}
