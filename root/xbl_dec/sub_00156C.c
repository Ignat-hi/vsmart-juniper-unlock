__int64 __fastcall sub_156C(__int64 a1, unsigned int a2, __int64 a3, unsigned int a4)
{
  __int64 v5; // x20
  __int64 v6; // x19
  __int64 v7; // x21
  __int64 v8; // x23
  __int64 v9; // x0
  __int64 v11; // x0
  __int64 v12; // x0
  __int64 v13; // x23
  __int64 (__fastcall *v14)(void *, _QWORD, __int64 *, __int64, int *, __int64); // x15
  __int64 v15; // x3
  const char *v16; // x1
  __int64 (__fastcall *v17)(void *, _QWORD, __int64 *, __int64, int *, __int64); // x17
  int v18; // w22
  int v19; // w8
  __int64 v20; // x2
  __int64 (__fastcall *v21)(void *, _QWORD, __int64 *, __int64, _DWORD *, __int64); // x16
  __int64 v22; // x0
  __int64 v23; // x10
  __int64 v24; // x9
  __int64 v25; // x30
  __int64 (__fastcall *v26)(void *, _QWORD, _UNKNOWN **); // x9
  __int64 v27; // x19
  __int64 v28; // x0
  int v29; // [xsp+0h] [xbp-140h]
  unsigned int v30; // [xsp+Ch] [xbp-134h] BYREF
  __int64 v31; // [xsp+10h] [xbp-130h] BYREF
  int v32; // [xsp+1Ch] [xbp-124h] BYREF
  __int64 v33; // [xsp+20h] [xbp-120h]
  __int64 v34; // [xsp+28h] [xbp-118h]
  __int64 *v35; // [xsp+30h] [xbp-110h]
  __int64 v36; // [xsp+38h] [xbp-108h]
  _DWORD v37[2]; // [xsp+40h] [xbp-100h] BYREF
  unsigned int v38; // [xsp+48h] [xbp-F8h]
  __int64 v39; // [xsp+50h] [xbp-F0h] BYREF
  int v40; // [xsp+58h] [xbp-E8h]
  int v41; // [xsp+60h] [xbp-E0h] BYREF
  int v42; // [xsp+64h] [xbp-DCh]
  unsigned int v43; // [xsp+68h] [xbp-D8h]
  __int64 v44; // [xsp+70h] [xbp-D0h] BYREF
  int v45; // [xsp+78h] [xbp-C8h]
  __int64 v46; // [xsp+80h] [xbp-C0h] BYREF
  int v47; // [xsp+8Ch] [xbp-B4h] BYREF
  _BYTE v48[4]; // [xsp+90h] [xbp-B0h] BYREF
  _BYTE v49[4]; // [xsp+94h] [xbp-ACh] BYREF
  _BYTE v50[64]; // [xsp+98h] [xbp-A8h] BYREF
  _BYTE v51[32]; // [xsp+D8h] [xbp-68h] BYREF
  __int64 v52; // [xsp+F8h] [xbp-48h]
  __int64 vars0; // [xsp+140h] [xbp+0h] BYREF

  v5 = a3;
  v6 = a2;
  v7 = 0x8000000000000002uLL;
  v52 = qword_E000;
  v49[0] = 0;
  v48[0] = 0;
  v47 = 0;
  v46 = 4;
  if ( a3 == 0 || a4 == 0 )
  {
    v9 = sub_5214(0x80000000LL, "VB: RWDeviceState: Invalid parameters!\n");
    goto LABEL_7;
  }
  v8 = sub_391C(v48);
  if ( v8 != 0 )
  {
    v9 = sub_5214(0x80000000LL, "VB: RWDeviceState: Cannot read security state with no rpmb check!\n");
LABEL_5:
    v7 = v8;
    goto LABEL_7;
  }
  v11 = sub_4E9C("devinfo");
  sub_4F18(v51, "devinfo", v11);
  v12 = sub_4E9C("devinfo");
  v9 = sub_2834(v51, v50, v12);
  if ( v9 == 0 )
  {
    if ( v48[0] != 0 )
    {
      v8 = (*((__int64 (__fastcall **)(void *, _QWORD, _UNKNOWN **))off_E2D0 + 40))(&unk_E0E8, 0, &off_E208);
      if ( v8 != 0 )
      {
        v9 = sub_5214(0x80000000LL, "VB: RWDeviceState: Cannot locate gQcomQseecomProtocolGuid!\n");
        goto LABEL_5;
      }
      if ( dword_E1F4 == 0 )
      {
        if ( (*(__int64 (__fastcall **)(const __int16 *, void *, _QWORD, __int64 *, int *))(qword_E2F8 + 72))(
               L"keymaster",
               &unk_E038,
               0,
               &v46,
               &v47) != 0 )
        {
          v13 = (*((__int64 (__fastcall **)(void *, const char *, int *))off_E208 + 1))(off_E208, "keymaster", &v47);
          if ( v13 != 0 )
          {
            v9 = sub_5214(0x80000000LL, "VB: RWDeviceState: Failed in QseecomStartApp status = %d\n", v13);
            v7 = v13;
            goto LABEL_7;
          }
        }
        dword_E1F4 = v47;
      }
    }
    if ( (_DWORD)v6 != 0 )
    {
      if ( (_DWORD)v6 != 1 )
      {
        v9 = sub_5214(0x80000000LL, "VB: RWDeviceState: invalid operation op = %x \n", v6);
        goto LABEL_7;
      }
      if ( v48[0] == 0 )
      {
        v7 = sub_2A28(v50, v5, a4);
        if ( v7 != 0 )
        {
          v9 = sub_5214(0x80000000LL, " VB: RWDeviceState: write_partition err! status: %d\n", v7);
          goto LABEL_7;
        }
        goto LABEL_50;
      }
      v45 = 0;
      v44 = 0;
      v40 = 0;
      v39 = 0;
      v41 = -1;
      v42 = 0;
      v43 = 0;
      v37[1] = 0;
      v38 = 0;
      v37[0] = -1;
      v6 = sub_6CA4(1);
      if ( v6 != 0 )
      {
        v14 = *((__int64 (__fastcall **)(void *, _QWORD, __int64 *, __int64, int *, __int64))off_E208 + 3);
        LODWORD(v44) = 514;
        HIDWORD(v44) = v6;
        v45 = 4096;
        if ( v14(off_E208, (unsigned int)dword_E1F4, &v44, 12, &v41, 12) != 0 || v43 != 0 )
        {
          v7 = sub_38C0(v49);
          if ( v7 == 0 )
          {
            if ( v49[0] != 0 )
            {
              v15 = v43;
              v16 = "VB: RWDeviceState: wread_req err ! status: %d read status: %d \n";
LABEL_44:
              v9 = sub_5214(0x80000000LL, v16, 0, v15);
LABEL_45:
              v7 = 80;
LABEL_46:
              v18 = 0;
              v19 = 0;
              if ( v6 == 0 )
                goto LABEL_48;
              goto LABEL_47;
            }
            v23 = sub_2A28(v50, v5, a4);
            if ( v23 != 0 )
            {
              v9 = sub_5214(0x80000000LL, " VB: RWDeviceState: write_partition err! status: %d\n", v23);
              goto LABEL_45;
            }
LABEL_62:
            v18 = 1;
            goto LABEL_63;
          }
          goto LABEL_32;
        }
        v20 = v5;
        v5 = 4096;
        sub_4BA8(v6, 4096, v20, a4);
        v21 = *((__int64 (__fastcall **)(void *, _QWORD, __int64 *, __int64, _DWORD *, __int64))off_E208 + 3);
        LODWORD(v39) = 515;
        HIDWORD(v39) = v6;
        v40 = 4096;
        v22 = v21(off_E208, (unsigned int)dword_E1F4, &v39, 12, v37, 12);
        if ( v22 != 0 || v38 != 0 )
        {
          v9 = sub_5214(0x80000000LL, "VB: RWDeviceState: write_req err! staus %d write status %d\n", v22, v38);
          goto LABEL_45;
        }
        goto LABEL_57;
      }
      v9 = sub_5214(0x80000000LL, "VB: RWDeviceState: mem allocation for write failed!\n");
      goto LABEL_41;
    }
    if ( v48[0] != 0 )
    {
      v45 = 0;
      v44 = 0;
      v42 = 0;
      v43 = 0;
      v41 = -1;
      v6 = sub_6CA4(1);
      if ( v6 != 0 )
      {
        v17 = *((__int64 (__fastcall **)(void *, _QWORD, __int64 *, __int64, int *, __int64))off_E208 + 3);
        LODWORD(v44) = 514;
        HIDWORD(v44) = v6;
        v45 = 4096;
        if ( v17(off_E208, (unsigned int)dword_E1F4, &v44, 12, &v41, 12) != 0 || v43 != 0 )
        {
          v7 = sub_38C0(v49);
          if ( v7 == 0 )
          {
            if ( v49[0] != 0 )
            {
              v15 = v43;
              v16 = "VB: RWDeviceState: read_req err ! status: %d read status: %d \n";
              goto LABEL_44;
            }
            v24 = sub_288C(v50, v5, a4);
            if ( v24 != 0 )
            {
              v9 = sub_5214(0x80000000LL, " VB: RWDeviceState: read_partition err! status: %d\n", v24);
              goto LABEL_45;
            }
            goto LABEL_62;
          }
LABEL_32:
          v9 = sub_5214(0x80000000LL, "VB: RWDeviceState: Cannot read security state!\n");
          goto LABEL_46;
        }
        sub_4BA8(v5, a4, v6, 4096);
LABEL_57:
        v18 = 0;
LABEL_63:
        v7 = 0;
LABEL_47:
        v9 = sub_6CB4(v6, 1);
        v19 = v18;
LABEL_48:
        if ( v7 != 0 )
          goto LABEL_7;
        if ( v19 == 0 )
        {
          v9 = sub_5214(0x80000000LL, "VB: RWDeviceState: Succeed using rpmb!\n");
          goto LABEL_52;
        }
LABEL_50:
        v9 = sub_5214(0x80000000LL, "VB: RWDeviceState: Succeed using devinfo!\n");
LABEL_52:
        v7 = 0;
        goto LABEL_7;
      }
      v9 = sub_5214(0x80000000LL, "VB: RWDeviceState: mem allocation for read failed!\n");
LABEL_41:
      v7 = 0;
      goto LABEL_46;
    }
    v7 = sub_288C(v50, v5, a4);
    if ( v7 == 0 )
      goto LABEL_50;
    v9 = sub_5214(0x80000000LL, " VB: RWDeviceState: read_partition err! status = %x\n", v7);
  }
LABEL_7:
  if ( qword_E000 == v52 )
    return v7;
  sub_10D8(v9);
  v33 = v5;
  v34 = v6;
  v35 = &vars0;
  v36 = v25;
  v26 = *((__int64 (__fastcall **)(void *, _QWORD, _UNKNOWN **))off_E2D0 + 40);
  v32 = 0;
  v31 = 4;
  v30 = 0;
  v27 = v26(&unk_E0E8, 0, &off_E210);
  if ( v27 == 0 )
  {
    if ( dword_E1F4 == 0 )
    {
      if ( (*(__int64 (__fastcall **)(const __int16 *, void *, _QWORD, __int64 *, int *))(qword_E2F8 + 72))(
             L"keymaster",
             &unk_E038,
             0,
             &v31,
             &v32) != 0 )
      {
        v27 = (*((__int64 (__fastcall **)(void *, const char *, int *))off_E210 + 1))(off_E210, "keymaster", &v32);
        if ( v27 != 0 )
        {
          sub_5214(0x80000000LL, "VB: Send_Milestone: QseecomStartApp failed! status: %d\n", v27);
          return v27;
        }
      }
      dword_E1F4 = v32;
    }
    v28 = (*((__int64 (**)(void))off_E210 + 3))();
    if ( v28 != 0 || v29 != 0 )
    {
      sub_5214(0x80000000LL, "VB: Send_Milestone: QseecomSendCmd failed! status: %d rsp: %d\n", v28, v29);
      return 80;
    }
    else
    {
      v27 = sub_3A6C(10, &v30);
      if ( v27 == 0 )
      {
        if ( (unsigned __int8)sub_3A38(v30) != 0 )
        {
          v27 = sub_3978(22);
          if ( v27 != 0 )
            sub_5214(0x80000000LL, "QCOM_VB_Send_Milestone: set_fuse (TZ_HLOS_BL_MILESTONE_FUSE) fails!\n");
        }
        else
        {
          sub_5214(
            0x80000000LL,
            "QCOM_VB_Send_Milestone: TZ didn't support this feature! Version: major = %d, minor = %d, patch = %d\n",
            v30 >> 22,
            (v30 >> 12) & 0x3FF,
            v30 & 0x3FF);
          return 0;
        }
      }
    }
    return v27;
  }
  sub_5214(0x80000000LL, "VB: Send_Milestone: Cannot locate gQcomQseecomProtocolGuid!\n");
  return v27;
}
