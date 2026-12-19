package com.canteen.controller;

import com.canteen.aspect.OpLog;
import com.canteen.common.BizException;
import com.canteen.common.Result;
import com.canteen.dto.ChangePasswordDTO;
import com.canteen.dto.LoginRequest;
import com.canteen.dto.RegisterRequest;
import com.canteen.dto.UpdateProfileDTO;
import com.canteen.service.RedisSupport;
import com.canteen.service.UserService;
import com.canteen.vo.LoginResponse;
import com.canteen.vo.UserProfileVO;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import lombok.RequiredArgsConstructor;
import javax.servlet.http.HttpServletRequest;
import org.springframework.validation.annotation.Validated;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

/**
 * 用户认证接口：注册 / 登录（均无需 token）
 */
@Tag(name = "用户认证")
@RestController
@RequestMapping("/api/user")
@RequiredArgsConstructor
public class UserController {

    private final UserService userService;
    private final RedisSupport redisSupport;

    @Operation(summary = "注册（默认 STUDENT 角色，成功即自动登录）")
    @OpLog(module = "用户", action = "注册")
    @PostMapping("/register")
    public Result<LoginResponse> register(@Validated @RequestBody RegisterRequest request) {
        return Result.success(userService.register(request));
    }

    @Operation(summary = "商家入驻注册（注册账号 + 待审核档口申请，成功即自动登录）")
    @OpLog(module = "用户", action = "商家入驻")
    @PostMapping("/register-merchant")
    public Result<LoginResponse> registerMerchant(@Validated @RequestBody com.canteen.dto.RegisterMerchantRequest request) {
        return Result.success(userService.registerMerchant(request));
    }

    @Operation(summary = "登录（返回 JWT token 与角色）")
    @OpLog(module = "用户", action = "登录")
    @PostMapping("/login")
    public Result<LoginResponse> login(HttpServletRequest servletRequest,
                                       @Validated @RequestBody LoginRequest request) {
        String user = request.getUsername() == null ? "unknown" : request.getUsername().trim().toLowerCase();
        // 按「IP + 用户名」限流，避免有人仅凭用户名就能锁死他人账号；成功登录也计数但阈值足够宽松
        String ip = servletRequest.getRemoteAddr();
        String key = ip + ":" + user;
        if (!redisSupport.tryAcquire("login:" + key, 20, 60)) {
            throw new BizException("登录尝试过于频繁，请稍后再试");
        }
        return Result.success(userService.login(request));
    }

    @Operation(summary = "当前用户资料")
    @GetMapping("/profile")
    public Result<UserProfileVO> profile() {
        return Result.success(userService.profile());
    }

    @Operation(summary = "修改当前用户资料")
    @OpLog(module = "用户", action = "修改资料")
    @PutMapping("/profile")
    public Result<UserProfileVO> updateProfile(@Validated @RequestBody UpdateProfileDTO dto) {
        return Result.success(userService.updateProfile(dto));
    }

    @Operation(summary = "修改密码")
    @OpLog(module = "用户", action = "修改密码")
    @PostMapping("/change-password")
    public Result<Void> changePassword(@Validated @RequestBody ChangePasswordDTO dto) {
        userService.changePassword(dto);
        return Result.success();
    }
}
