package com.canteen.controller;

import com.canteen.common.BizException;
import com.canteen.common.Result;
import com.canteen.common.SecurityUtil;
import com.canteen.entity.Rider;
import com.canteen.mapper.OrderInfoMapper;
import com.canteen.mapper.RiderMapper;
import com.canteen.service.RedisSupport;
import com.canteen.service.RiderService;
import com.canteen.vo.OrderVO;
import com.canteen.vo.RiderVO;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import lombok.RequiredArgsConstructor;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

import java.util.List;

@Tag(name = "校园配送端-接单配送（勤工助学）")
@RestController
@RequestMapping("/api/rider")
@RequiredArgsConstructor
public class RiderApiController {

    private final RiderService riderService;
    private final RiderMapper riderMapper;
    private final OrderInfoMapper orderInfoMapper;
    private final RedisSupport redisSupport;

    private Long currentRiderId() {
        Long userId = SecurityUtil.getUserId();
        Rider rider = riderMapper.selectByUserId(userId);
        if (rider == null) {
            throw new BizException("当前账号未绑定校园配送员档案");
        }
        return rider.getId();
    }

    @Operation(summary = "当前校园配送员档案")
    @GetMapping("/me")
    public Result<RiderVO> me() {
        return Result.success(riderService.me(SecurityUtil.getUserId()));
    }

    @Operation(summary = "抢单大厅：待分配的配送单")
    @GetMapping("/orders/pending")
    public Result<List<OrderVO>> pending() {
        return Result.success(orderInfoMapper.selectPageDelivery(0));
    }

    @Operation(summary = "我接的配送单")
    @GetMapping("/orders/mine")
    public Result<List<OrderVO>> mine() {
        return Result.success(riderService.myOrders(currentRiderId()));
    }

    @Operation(summary = "抢单（并发只有一人成功）")
    @PostMapping("/orders/{orderId}/grab")
    public Result<Void> grab(@PathVariable Long orderId) {
        Long riderId = currentRiderId();
        if (!redisSupport.tryAcquire("rider:grab:" + riderId, 30, 60)) {
            throw new BizException("操作过于频繁，请稍后再试");
        }
        riderService.grab(riderId, orderId);
        return Result.success();
    }

    @Operation(summary = "我接的单标记送达")
    @PostMapping("/orders/{orderId}/deliver")
    public Result<Void> deliver(@PathVariable Long orderId) {
        riderService.deliverMine(currentRiderId(), orderId);
        return Result.success();
    }
}
